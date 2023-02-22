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
	// f, _ := ioutil.ReadFile("./README.md")
	id := uuid.New().String()
	// client.Upload(id, f)

	// down file
	f, _ := client.Down(id)
	ioutil.WriteFile("id", f, fs.FileMode(os.O_RDWR))
}
