package main

import (
	"crypto/tls"
	"fmt"
	"io/fs"
	"io/ioutil"
	"net/http"
	"os"
	"time"

	gocephclient "devops.aishu.cn/AISHUDevOps/AnyFabric/_git/go-ceph-client/go-ceph-client"
	"github.com/google/uuid"
)

func main() {
	clientSingleton := &http.Client{
		Transport: &http.Transport{
			TLSClientConfig:       &tls.Config{InsecureSkipVerify: true},
			MaxIdleConnsPerHost:   100,
			MaxIdleConns:          100,
			IdleConnTimeout:       90 * time.Second,
			TLSHandshakeTimeout:   10 * time.Second,
			ExpectContinueTimeout: 1 * time.Second,
		},
		Timeout: 10 * time.Second, // TODO in env
	}
	client, err := gocephclient.NewCephClient(clientSingleton)
	if err != nil {
		fmt.Println(err)
		return
	}
	// upload file
	f, _ := ioutil.ReadFile("/data/Python-3.8.6.tgz")
	// id := "abcdefg.sh"
	id := uuid.New().String()
	s1 := time.Now()
	client.Upload(id, f)
	tc := time.Since(s1) //计算耗时
	fmt.Printf("upload time cost = %v\n", tc)

	// down file
	s2 := time.Now()
	f, _ = client.Down(id)
	tc2 := time.Since(s2) //计算耗时
	fmt.Printf("down time cost = %v\n", tc2)
	ioutil.WriteFile("python.tar.gz", f, fs.FileMode(os.O_RDWR))
}
