package gocephclient

import (
	"bytes"
	"crypto/hmac"
	"crypto/sha1"
	"encoding/base64"
	"errors"
	"fmt"
	"io"
	"io/ioutil"
	"net/http"
	"os"
	"sync"
	"time"
)

var (
	cephClientOnce      sync.Once
	cephClientSingleton CephClient
)

type CephClient interface {
	Upload(id string, data []byte) (err error)
	Down(id string) (data []byte, err error)
}

type cephClient struct {
	addr       string // ceph addr
	protocol   string // ceph protocol
	ak         string // ceph Access Key ID
	sk         string // ceph Secret Access Key
	bucket     string // ceph bucket
	httpClient *http.Client
}

func NewCephClient(httpClient *http.Client) (CephClient, error) {
	var err error
	cephClientOnce.Do(func() {
		var addr, protocol, ak, sk, bucket string
		if addr = os.Getenv("CEPH_HOST"); addr == "" {
			err = errors.New("need to set $CEPH_HOST")
			return
		}
		if protocol = os.Getenv("CEPH_PROTOCOL"); protocol == "" {
			err = errors.New("need to set $CEPH_PROTOCOL")
			return
		}
		if ak = os.Getenv("CEPH_ACCESS_KEY"); ak == "" {
			err = errors.New("need to set $CEPH_ACCESS_KEY")
			return
		}
		if sk = os.Getenv("CEPH_SECRET_ACCESS_KEY"); sk == "" {
			err = errors.New("need to set $CEPH_SECRET_ACCESS_KEY")
			return
		}
		if bucket = os.Getenv("CEPH_BUCKET"); bucket == "" {
			err = errors.New("need to set $CEPH_BUCKET")
			return
		}
		cephClientSingleton = &cephClient{
			addr:       addr,
			protocol:   protocol,
			ak:         ak,
			sk:         sk,
			bucket:     bucket,
			httpClient: httpClient,
		}
	})

	return cephClientSingleton, err
}

func (c *cephClient) SignRequest(req *http.Request) {
	req.Header.Set("Date", time.Now().UTC().Format(http.TimeFormat))
	hm := hmac.New(sha1.New, []byte(c.sk))
	ss := fmt.Sprintf("%v\n\n\n%v\n%v", req.Method, req.Header["Date"][0], req.URL.Path)
	io.WriteString(hm, ss)

	authHeader := new(bytes.Buffer)
	fmt.Fprintf(authHeader, "AWS %s:", c.ak)
	encoder := base64.NewEncoder(base64.StdEncoding, authHeader)
	encoder.Write(hm.Sum(nil))
	encoder.Close()
	req.Header.Set("Authorization", authHeader.String())
}

func (c *cephClient) CreateRequest(objID string, method string) *http.Request {
	url := c.protocol + "://" + c.addr + "/" + c.bucket + "/" + objID
	req, _ := http.NewRequest(method, url, nil)
	return req
}

// id UUIDV4
// The unique identifier for the storage object id
// content store object content
func (c *cephClient) Upload(id string, data []byte) (err error) {
	if data == nil {
		var errorEmptyData = errors.New("data cannot be null")
		return errorEmptyData
	}
	req := c.CreateRequest(id, http.MethodPut)
	req.ContentLength = int64(len(data))
	body := bytes.NewBuffer(data)
	req.Body = ioutil.NopCloser(body)
	c.SignRequest(req)
	res, err := c.httpClient.Do(req)
	if err != nil {
		return err
	}
	defer res.Body.Close()
	if res.StatusCode != http.StatusOK {
		err = fmt.Errorf("ERROR: GetDocConfig: Response = %v", res.StatusCode)
		return
	}
	return
}

func (c *cephClient) Down(id string) (content []byte, err error) {
	req := c.CreateRequest(id, http.MethodGet)
	c.SignRequest(req)
	resp, err := c.httpClient.Do(req)
	if err != nil {
		return
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		err = fmt.Errorf("ERROR: GetDocConfig: Response = %v", resp.StatusCode)
		return
	}
	return ioutil.ReadAll(resp.Body)
}
