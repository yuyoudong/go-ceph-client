# sdk介绍 
对接ceph s3协议实现文件内容的存储和下载
目前实现的接口仅存储文件内容，文件元数据业务系统自行管理

# 使用说明
使用 go get devops.aishu.cn/AISHUDevOps/AnyFabric/_git/go-ceph-client 安装
使用参考main.go
s3_ceph.sh为实现s3协议bash脚本

# 依赖
需要配置ceph存储相关环境变量，请参考dev.env