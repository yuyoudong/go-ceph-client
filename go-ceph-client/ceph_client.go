package gocephclient

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"io/ioutil"
	"net/http"
	"os"
	"sync"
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

type bucketInfo struct {
	AccessId           string `json:"accessId"`
	AccessKey          string `json:"accessKey"`
	CdnName            string `json:"cdnName"`
	HttpPort           int    `json:"httpPort"`
	HttpsPort          int    `json:"httpsPort"`
	InternalServerName string `json:"internalServerName"`
	Name               string `json:"name"`
	Provider           string `json:"provider"`
	ProviderDetail     string `json:"providerDetail"`
	ServerName         string `json:"serverName"`
}
type StorageInfo struct {
	StorageName    string     `json:"storageName"`
	StorageId      string     `json:"storageId"`
	SiteId         string     `json:"siteId"`
	OssgwPort      string     `json:"ossgwPort"`
	OssgwHttpsPort string     `json:"ossgwHttpsPort"`
	OssgwHost      string     `json:"ossgwHost"`
	IsDefault      bool       `json:"isDefault"`
	IsCacheBucket  bool       `json:"isCacheBucket"`
	InternalgwPort string     `json:"internalgwPort"`
	InternalgwHost string     `json:"internalgwHost"`
	HasOSSGW       bool       `json:"hasOSSGW"`
	Enabled        bool       `json:"enabled"`
	App            string     `json:"app"`
	t              bucketInfo `json:"bucketInfo"`
}

// type ObjectStorageInfo struct {
// 	Infos []*StorageInfo
// }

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

func (c *cephClient) SignRequest(req *http.Request, info *UploadInfo) {
	req.Header.Set("x-amz-date", info.Headers.XAmzDate)
	req.Header.Set("Authorization", info.Headers.Authorization)
	req.Header.Set("Content-Type", info.Headers.ContentType)
}

func (c *cephClient) CreateRequest(objID string, method string, url string) *http.Request {
	req, _ := http.NewRequest(method, url, nil)
	return req
}

func GetStorageId() string {
	addr := "10.4.133.63"
	url := "http" + "://" + addr + "/api/ossgateway/v1/objectstorageinfo?isCache=false"
	client := &http.Client{}
	reqest, _ := http.NewRequest("GET", url, nil)
	resp, err := client.Do(reqest)
	if err != nil {
		return ""
	}
	defer resp.Body.Close()
	body, err := ioutil.ReadAll(resp.Body)
	res := make([]StorageInfo, 0)
	if err = json.Unmarshal(body, &res); err != nil {
		return ""
	}
	for i := range res {
		if res[i].App == "af" {
			return res[i].StorageId
		}
	}
	return ""
}

type FormField struct{}
type Headers struct {
	Authorization string `json:"Authorization"`
	ContentType   string `json:"Content-Type"`
	XAmzDate      string `json:"x-amz-date"`
}
type UploadInfo struct {
	FormField FormField `json:"form_field"`
	Headers   Headers   `json:"headers"`
	Method    string    `json:"method"`
	Url       string    `json:"url"`
}

func GetInfo(storage_id string, file string, method string) (*UploadInfo, error) {
	addr := "10.4.133.63"
	var url string
	if method == "upload" {
		url = "http" + "://" + addr + "/api/ossgateway/v1/upload/" + storage_id + "/" + file + "?request_method=PUT"
	} else if method == "download" {
		url = "http" + "://" + addr + "/api/ossgateway/v1/" + "download/" + storage_id + "/" + file
	} else {
		return nil, errors.New("get info only support get or head")
	}
	fmt.Println(url)
	client := &http.Client{}
	reqest, _ := http.NewRequest("GET", url, nil)
	resp, err := client.Do(reqest)
	fmt.Println(resp)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	body, _ := ioutil.ReadAll(resp.Body)
	res := new(UploadInfo)
	if err = json.Unmarshal(body, res); err != nil {
		return nil, err
	}
	return res, nil
}

/*
1、get storage_id from oss;
2、get upload info from oss
3、put byte to oss
*/
func (c *cephClient) Upload(id string, data []byte) (err error) {
	if data == nil {
		var errorEmptyData = errors.New("data cannot be null")
		return errorEmptyData
	}
	storage_id := GetStorageId()
	if storage_id == "" {
		fmt.Println("fail get storage id from oss")
		var errorStorayId = errors.New("fail get storage id from oss")
		return errorStorayId
	}
	res_info, err := GetInfo(storage_id, id, "upload")
	if err != nil {
		fmt.Println("fail get put info from oss")
		var errorGetInfo = errors.New("fail get put info from oss")
		return errorGetInfo
	}
	req := c.CreateRequest(id, res_info.Method, res_info.Url)
	req.ContentLength = int64(len(data))
	fmt.Println(len(data))
	body := bytes.NewBuffer(data)
	req.Body = ioutil.NopCloser(body)
	c.SignRequest(req, res_info)
	res, err := c.httpClient.Do(req)
	if err != nil {
		return err
	}
	fmt.Println(res.StatusCode)
	defer res.Body.Close()
	if res.StatusCode != http.StatusOK {
		err = fmt.Errorf("ERROR: GetDocConfig: Response = %v", res.StatusCode)
		return
	}
	fmt.Println("上传完毕")
	return
}

// id UUIDV4
// The unique identifier for the storage object id
// content store object content
//
//	func (c *cephClient) Upload(id string, data []byte) (err error) {
//		if data == nil {
//			var errorEmptyData = errors.New("data cannot be null")
//			return errorEmptyData
//		}
//		req := c.CreateRequest(id, http.MethodPut)
//		req.ContentLength = int64(len(data))
//		body := bytes.NewBuffer(data)
//		req.Body = ioutil.NopCloser(body)
//		c.SignRequest(req)
//		res, err := c.httpClient.Do(req)
//		if err != nil {
//			return err
//		}
//		defer res.Body.Close()
//		if res.StatusCode != http.StatusOK {
//			err = fmt.Errorf("ERROR: GetDocConfig: Response = %v", res.StatusCode)
//			return
//		}
//		return
//	}

func (c *cephClient) Down(id string) (content []byte, err error) {
	storage_id := GetStorageId()
	if storage_id == "" {
		var errorStorayId = errors.New("fail get storage id from oss")
		return nil, errorStorayId
	}
	res_info, err := GetInfo(storage_id, id, "download")
	if err != nil {
		fmt.Println("fail get download info from oss")
		var errorGetInfo = errors.New("fail get download info from oss")
		return nil, errorGetInfo
	}

	req := c.CreateRequest(id, res_info.Method, res_info.Url)
	c.SignRequest(req, res_info)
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
