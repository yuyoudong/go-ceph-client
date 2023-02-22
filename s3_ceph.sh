#!/bin/sh
export LANG="en_US.UTF-8"

#前4个参数为必须项：操作类型、主机、AK、SK
if [ $# -lt 4 ];then
        usage
        exit 0
fi

hostip=$2
if [[ "${hostip}" =~ ":" ]];then
    host=${hostip}
else
    port=10001
    host=${hostip}:${port} 
fi

Id=$3
Key=$4

#基本函数
#获取签名,curl操作中signature部分
get_sig(){
    dateValue="`TZ=GMT date +'%a, %d %b %Y %H:%M:%S GMT'`"
    echo ${dateValue}
    #格式：HTTP方法(PUT/GET/DELETE)\n(Content-MD5省略了)\n(Content-Type省略了)\ndateValue\nCanonicalizedAmzHeaders+CanonicalizedResource
    #CanonicalizedAmzHeaders为x-amz-开头的字段整理而成，CanonicalizedResource为要访问的资源（bucket/object及子资源描述）
    stringToSign="$1\n\n\n${dateValue}\n${resource}"
    echo ${stringToSign}
    #echo "\${Key} = ${Key}"
    #signature主要为stringToSig用AK取SHA1，然后base64处理
    echo ${key}
    signature=`echo -en ${stringToSign} | openssl sha1 -hmac ${Key} -binary | base64`
}

get_sig_api(){
    dateValue="`TZ=GMT date +'%a, %d %b %Y %H:%M:%S GMT'`"
    stringToSign="$1\n\n\n${dateValue}\n${resource}"
    echo "\${Key} = ${Key}"
    signature=`echo -en ${stringToSign} | openssl sha1 -hmac d41d8cd98f00b204e9800998ecf8427e -binary | base64`
}

#list_bucket操作，传入参数为GET
#bucket、子资源
action(){
    if [ "$3" != "" ]; then
            resource=/$2?$3
    else
            resource=/$2
    fi
    #resource=/$2
    url="http://${host}${resource}?$3"
    get_sig $1
    cmd="curl -X $1 -H \"Date: ${dateValue}\" -H \"Authorization: AWS ${Id}:${signature}\" \"${url}\""
    #echo "$cmd"
    curl -X $1 -H "Date: ${dateValue}"   -H "Authorization: AWS ${Id}:${signature}" "${url}"
}

action_api(){
    resource=/$2
    url="http://${host}${resource}?$3"
    get_sig_api $1
    #cmd="curl -X $1 -H \"Date: ${dateValue}\" -H \"Authorization: AWS ${Id}:${signature}\" \"${url}\""
    #echo "$cmd"
    curl -X $1 -H "Date: ${dateValue}"   -H "Authorization: AWS DEFAULT.SYSTEM.USER:${signature}" "${url}"
}

#create_bucket操作，此处不是很懂，见???处
#delete_bucket操作，传入DELETE及bucket名
#list_object操作，传入GET、bucket名、子资源信息
#-i不打印返回结果
action_i(){
    if [ "$3" != "" ]; then
            resource=/$2?$3
    else
            resource=/$2
    fi
    url="http://${host}${resource}"
    get_sig $1
    cmd="curl -i -s -X $1 -H \"Date: ${dateValue}\" -H \"Authorization: AWS ${Id}:${signature}\" \"${url}\""
    echo "$cmd"
    curl -i -s -X $1 -H "Date: ${dateValue}"  -H "Authorization: AWS ${Id}:${signature}" "${url}"
}

action_o(){
    dest=$3
    resource=/$2
    get_sig $1
    if [ "$4" != "" ]; then
        url="http://${host}${resource}?$4"
    else
        url="http://${host}${resource}"
    fi
    cmd="curl -X $1 -H \"Date: ${dateValue}\" -H \"Authorization: AWS ${Id}:${signature}\" \"${url}\" -o ${dest}"
    echo "$cmd"
    curl -X $1 -H "Date: ${dateValue}"   -H "Authorization: AWS ${Id}:${signature}" "${url}" -o ${dest}
}

#create_bucket操作,需要额外配置信息(data):所属region及副本数，传入PUT及Bucket名
#create_bucket_worm操作，需要额外配置信息(data)：所属region及副本数，还有WORM信息，传入PUT及Bucket名
action_d(){
    resource=/$2
    dateValue="`TZ=GMT date +'%a, %d %b %Y %H:%M:%S GMT'`"
    stringToSign="$1\n\napplication/xml\n${dateValue}\n${resource}"
    signature=`echo -en ${stringToSign} | openssl sha1 -hmac ${Key} -binary | base64`
    url="http://${host}${resource}"
    curl -X $1 -o /dev/null -s -w %{http_code} -H "Date: ${dateValue}" -H "Authorization: AWS ${Id}:${signature}" -H "Content-Type: application/xml" ${url} -d "${data}"
}

#upload_object操作，传入PUT bucket/object 本地文件
action_add_body(){
    resource=/$2
    acl_file=$3
    get_sig $1
    url="http://${host}${resource}?$4"
    cmd="curl -i -X $1 -T ${acl_file} -H \"Date: ${dateValue}\" -H \"Authorization: AWS ${Id}:${signature}\" \"${url}\""
    echo "$cmd"
    curl -i -X $1 -H "Date: ${dateValue}" -H "Authorization: AWS ${Id}:${signature}" "${url}" -T ${acl_file}
}

action_T(){
    resource=/$2
    acl_file=$3
    dateValue="`TZ=GMT date +'%a, %d %b %Y %H:%M:%S GMT'`"
    md5=`openssl md5 -binary ${acl_file}|base64`
    stringToSign="$1\n${md5}\n\n${dateValue}\n${resource}"
    signature=`echo -en ${stringToSign} | openssl sha1 -hmac ${Key} -binary | base64`
    url="http://${host}${resource}"
    cmd="curl -i -X $1 -T ${acl_file} -H \"Date: ${dateValue}\" -H \"Authorization: AWS ${Id}:${signature}\" \"${url}\""
    echo "$cmd"
    curl -i -T ${acl_file} -X $1 -H "Content-MD5: ${md5}" -H "Date: ${dateValue}" -H "Authorization: AWS ${Id}:${signature}" "${url}"
}

#无法采用基本函数使用curl的方法
upload_object_p () {
    source=$1
    resource=/$2/$3
    dateValue="`TZ=GMT date +'%a, %d %b %Y %H:%M:%S GMT'`"
    stringToSign="POST\n\n\n${dateValue}\n${resource}"
    signature=`echo -en ${stringToSign} | openssl sha1 -hmac ${Key} -binary | base64`
    url="http://${host}${resource}"
    echo "begin upload bucket ${source} to ${url}"
    cmd="curl -i -X POST -T \"${source}\" -H \"Date: ${dateValue}\" -H \"Authorization: AWS ${Id}:${signature}\" \"${url}\""
    echo "$cmd"
    curl -i -X POST -T "${source}" -H "Date: ${dateValue}" -H "Authorization: AWS ${Id}:${signature}" "${url}"
    echo "end upload bucket"
}

down_object_r() {
    dest=$3
    resource=/$1/$2
    r1=$4
    r2=$5
    dateValue="`TZ=GMT date +'%a, %d %b %Y %H:%M:%S GMT'`"
    stringToSign="GET\n\n\n${dateValue}\n${resource}"
    signature=`echo -en ${stringToSign} | openssl sha1 -hmac ${Key} -binary | base64`
	url="http://${host}${resource}"
	echo "begin down ${url} to ${dest}"
	cmd="curl -X GET -r \"$r1-$r2\" -H \"Date: ${dateValue}\" -H \"Authorization: AWS ${Id}:${signature}\" \"${url}\" -o ${dest}"
	echo "$cmd"
	curl -X GET -r "$r1-$r2" -H "Date: ${dateValue}" -H "Authorization: AWS ${Id}:${signature}" "${url}" -o ${dest}
    echo "end down"
}

set_acl(){
    resource=/$1?acl
    acl_str=$2
    ###public-read-write, private, public-read
    acl_public_p="private"
    acl_public_r="public-read"
    acl_public_wr="public-read-write"

    if [ ${acl_str} == ${acl_public_p} \
        -o ${acl_str} == ${acl_public_r} \
        -o ${acl_str} == ${acl_public_wr} ]; then
        echo "x-amz-acl:${acl_str}"
    else
        echo "{acl} value \"${acl_str}\" must be ${acl_public_p}, ${acl_public_r} or ${acl_public_wr}"
        exit 1
    fi

    dateValue="`TZ=GMT date +'%a, %d %b %Y %H:%M:%S GMT'`"
    stringToSign="PUT\n\n\n${dateValue}\nx-amz-acl:${acl_str}\n${resource}"
    signature=`echo -en ${stringToSign} | openssl sha1 -hmac ${Key} -binary | base64`
    url="http://${host}${resource}"
    echo "begin set bucket acl ${resource} ${url}"
    cmd="curl -i -X PUT -H \"Date: ${dateValue}\" -H \"x-amz-acl: ${acl_str}\" -H "Content-Length:0" -H \"Authorization: AWS ${Id}:${signature}\" \"${url}\""
    echo "$cmd"
    curl -i -X PUT -H "Date: ${dateValue}" -H "x-amz-acl: ${acl_str}" -H "Content-Length:0" -H "Authorization: AWS ${Id}:${signature}" "${url}"
    echo "end set bucket acl"
}

set_cors(){
    resource=/$1?cors
    cors_xml=$2
    dateValue="`TZ=GMT date +'%a, %d %b %Y %H:%M:%S GMT'`"
    stringToSign="PUT\n\n\n${dateValue}\n${resource}"
    signature=`echo -en ${stringToSign} | openssl sha1 -hmac ${Key} -binary | base64`
    url="http://${host}${resource}"
    echo "begin set bucket cors ${resource} ${url}"
    cmd="curl -i -X PUT -H \"Date: ${dateValue}\" -H \"Authorization: AWS ${Id}:${signature}\" -T ${2} \"${url}\""
    echo "$cmd"
    curl -i -X PUT -H "Date: ${dateValue}" -H "Authorization: AWS ${Id}:${signature}"  -T ${2} "${url}"
    echo "end set bucket cors"
}

get_cors(){
    resource=/$1?cors
    dateValue="`TZ=GMT date +'%a, %d %b %Y %H:%M:%S GMT'`"
    stringToSign="GET\n\n\n${dateValue}\n${resource}"
    signature=`echo -en ${stringToSign} | openssl sha1 -hmac ${Key} -binary | base64`
    url="http://${host}${resource}"
    echo "begin get bucket cors ${resource} ${url}"
    cmd="curl -i -X GET -H \"Date: ${dateValue}\" -H \"Authorization: AWS ${Id}:${signature}\" \"${url}\""
    echo "$cmd"
    curl -i -X GET -H "Date: ${dateValue}" -H "Authorization: AWS ${Id}:${signature}" "${url}"
    echo "end get bucket cors"
}


list_object_versions(){
   resource=/$2?versions
   get_sig $1
   url="http://${host}${resource}&prefix=$3"
   curl -i -X $1 -H "Date: ${dateValue}" -H "Authorization: AWS ${Id}:${signature}" "${url}" 
}

copy_object(){
   signresource="x-amz-copy-source:${2}\n${3}"
   resource=$3
   dateValue="`TZ=GMT date +'%a, %d %b %Y %H:%M:%S GMT'`"
   stringToSign="$1\n\n\n${dateValue}\n${signresource}"
   echo "\${Key} = ${Key}"
   signature=`echo -en ${stringToSign} | openssl sha1 -hmac ${Key} -binary | base64`  
   url="http://${host}${resource}"
   curl -i -X $1 -H "x-amz-copy-source: ${2}"  -H "Date: ${dateValue}" -H "Authorization: AWS ${Id}:${signature}" "${url}" 
}

post_object() {
    resource=/$1
    object=$2
    dateValue="`TZ=GMT date +'%a, %d %b %Y %H:%M:%S GMT'`"
    stringToSign="POST\n\nmultipart/form-data; boundary=------------------------715ea8eeaac6f4af\n${dateValue}\n${resource}"
    signature=`echo -en ${stringToSign} | openssl sha1 -hmac ${Key} -binary | base64`
    url="http://${host}${resource}"
    echo "begin upload bucket ${source} to ${url}"
    curl -i -v -X POST -H "Date: ${dateValue}"  -H "Content-type:multipart/form-data; boundary=------------------------715ea8eeaac6f4af" -H "Authorization: AWS ${Id}:${signature}" --data "
--------------------------715ea8eeaac6f4af
Content-Disposition: form-data; name="key"

${object}
--------------------------715ea8eeaac6f4af
Content-Disposition: form-data; name="file"; filenmae="testobj"
Content-Type: text/plain

fjaksifjalkdjflksjflksjfkdsjjjjkjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjfjdflksjdlkjsflksdjflkjsflkdsjdlkjsalkdfjlksdjflksjfdlksjflksjlkfdjskldjfjdlkjfsalfdkjlakj
--------------------------715ea8eeaac6f4af--
" "${url}"
    echo "end upload bucket"
}

usage(){
    echo "Usage: $0  "
    echo "          list_bucket | l_b {host} {id} {key}"
    echo "          create_bucket | c_b {host} {id} {key} {bucket} {region} {2/3/ec42s/ec42h/ec63h}"
    echo "          create_bucket_worm | c_b_w {host} {id} {key} {bucket} {region} {pmode} {ptype} {pvalue} {2/3/ec42s/ec42h/ec63h}"
    echo "          delete_bucket | d_b {host} {id} {key} {bucket} "
    echo "          list_object | l_o {host} {id} {key} {bucket} [{param}=persistence|lifecycle|versioning]"
    echo "          head_object | h_o {host} {id} {key} {bucket} {object}"
    echo "          upload_object | u_o {host} {id} {key} {path/to/file} {bucket} {object} "
    echo "          down_object | down_o {host} {id} {key} {bucket} {object} {path/to/file} "
    echo "          down_object_r | down_o_r {host} {id} {key} {bucket} {object} {path/to/file} {offset} {end_range}"
    echo "          delete_object | del_o {host} {id} {key} {bucket} {object} [versionId=]"
    echo "          get_acl | g_a {host} {id} {key} {bucket} "
    echo "          get_acl | g_a {host} {id} {key} {bucket}/{object} "
    echo "          set_acl | s_a {host} {id} {key} {bucket} {acl} "
    echo "          set_acl | s_a {host} {id} {key} {bucket}/{object} {acl} "
    echo "          get_worm | g_w {host} {id} {key} {bucket} [object]"    
    echo "          set_worm_bucket | s_w_b {host} {id} {key} {bucket} {type} {value}" 
    echo "          set_worm_object | s_w_o {host} {id} {key} {bucket} {object} {action} {expires}"
    echo "          get_bucket_version | g_b_ver {host} {id} {key} {bucket}"
    echo "          set_bucket_version | s_b_ver {host} {id} {key} {bucket}  {Enabled|Suspended}" 
    echo "          list_object_versions | l_o_ver {host} {id} {key} {bucket} {object}"	
    echo "          get_bucket_lifecycle | g_b_lc  {host} {id} {key} {bucket}"    
    echo "          set_bucket_lifecycle | s_b_lc {host} {id} {key} {bucket} {path/to/xml_file}" 
    echo "          delete_bucket_lifecycle | d_b_lc {host} {id} {key} {bucket}"
    echo "          copy_object | copy_o {host} {id} {key} {/src_bucket/srcobject} {/dest_bucket/destobject}"
    echo "          put_object_tag|p_o_tag {host} {id} {key} {bucket/object} {path/to/tagset/xml_file}"
    echo "          get_object_tag|g_o_tag {host} {id} {key} {bucket} {object}"
    echo "          delete_object_tag|del_o_tag {host} {id} {key} {bucket} {object}"
    echo "          set_bucket_acl | s_b_a {host} {id} {key} {bucket} user_type user_name acl"
    echo "          set_bucket_compression | s_b_com {host} {id} {key} {bucket} {compression_type}(none/snappy/zlib/random)"
    echo "          get_bucket_compression | g_b_com {host} {id} {key} {bucket}"
    echo "          set_bucket_encryption | s_b_enc {host} {id} {key} {bucket} {encryption}(none/aes256/AES256)"
    echo "          get_bucket_encryption | g_b_enc {host} {id} {key} {bucket}"
    echo "          set_cors | s_c {host} {id} {key} {bucket} {path/to/cors.xml}"
    echo "          get_cors | g_c {host} {id} {key} {bucket} "
    echo "          post_object | p_o {host} {id} {key} {bucket} {object}"
    echo 
    }


case "$1" in
    list_bucket | l_b)
        action GET
        ;;
    create_bucket | c_b)     
        if [ $# -gt 2 ]; then
            bucket_name=$5
            region=$6
            case "$7" in
                2)
                    placement_rule="rep2-placement"
                    ;;
                3)
                    placement_rule="rep3-placement"
                    ;;
                ec42s)
                    placement_rule="ec42s-placement"
                    ;;                
                ec42h)
                    placement_rule="ec42h-placement"
                    ;; 
                ec63h)
                    placement_rule="ec63h-placement"
                    ;;
                *)
                    placement_rule=""
                    ;;                
            esac                    
            data='<CreateBucketConfiguration xmlns="http://s3.amazonaws.com/doc/2006-03-01/"><LocationConstraint>'${region}':'${placement_rule}'</LocationConstraint></CreateBucketConfiguration>'            
            action_d PUT $5  
        #??????????
        elif  [ $# -lt 3 ]; then
            action_i PUT $5 
        else
            usage
		fi
        ;;
		
    create_bucket_worm | c_b_w)
        if [ $# -gt 8 ]; then
            bucket_name=$5
            region=$6
            pmode=$7 
            ptype=$8
            pvalue=$9
            case "${10}" in
                2)
                    placement_rule="rep2-placement"
                    ;;
                3)
                    placement_rule="rep3-placement"
                    ;;
                ec42s)
                    placement_rule="ec42s-placement"
                    ;;                
                ec42h)
                    placement_rule="ec42h-placement"
                    ;; 
                ec63h)
                    placement_rule="ec63h-placement"
				    ;;
                *)
                    placement_rule=""
                    ;;                
            esac 
            data='<CreateBucketConfiguration xmlns="http://s3.amazonaws.com/doc/2006-03-01/"><LocationConstraint>'${region}':'${placement_rule}'</LocationConstraint><Persistence><ComplianceMode>'${pmode}'</ComplianceMode><Duration><Type>'${ptype}'</Type><Value>'${pvalue}'</Value></Duration></Persistence></CreateBucketConfiguration>'
            action_d PUT $5 
        else
            usage
        fi            
        ;;
    delete_bucket | d_b)
            action_i DELETE $5
        ;;
    list_object | l_o)
            action_i GET $5 $6 
        ;;
    head_object | h_o)
            action_i HEAD $5/$6 
        ;;
    upload_object | u_o)
            action_add_body PUT $6/$7 $5
        ;;
    upload_object_p | u_o_p)
        if [ $# -gt 6 ]; then
            upload_object_p $5 $6 $7
        else
            usage
        fi
        ;;
    down_object | down_o)
        if [ $# -gt 6 ]; then
            key=$3
            action_o GET $5/$6 $7
        else
            usage
        fi
        ;;
    down_object_r | down_o_r)
        if [ $# -gt 8 ]; then
            down_object_r $5 $6 $7 $8 $9
        else
            usage
        fi
        ;;
    delete_object | del_o)
        if [ $# -gt 5 ]; then
            action_i DELETE $5/$6 
        else
            usage
        fi
        ;;
    get_acl | g_a)
            action_i GET $5?acl
        ;;
    set_acl | s_a)
            set_acl $5 $6
        ;;
    get_worm | g_w)
        if [ $# -eq 5 ]; then
            action_i GET $5?persistence
        elif [ $# -gt 5 ];then
            action_i GET $5/$6?persistence
        fi
        ;;
    set_acl | s_a)
            set_acl $5 $6
        ;;
    set_cors | s_c)
        if [ $# -gt 5 ]; then
            set_cors $5 $6
        else
            usage
        fi
        ;;
    get_cors | g_c)
        if [ $# -gt 4 ]; then
            get_cors $5
        else
            usage
        fi
        ;;
    set_worm_bucket | s_w_b)
        if [ $# -eq 7 ]; then
        type=$6
        value=$7
        data='<Persistence><Duration><Type>'$type'</Type><Value>'$value'</Value></Duration></Persistence>'
            action_d PUT $5?persistence
        else
            usage
        fi
        ;;
    set_worm_object | s_w_o)
        if [ $# -eq 8 ]; then
        action=$7
        expires=$8
        data='<Persistence><Action>'$action'</Action><Expires>'$expires'</Expires></Persistence>'
            action_d PUT $5/$6?persistence
        else
            usage
        fi
        ;;
    set_bucket_compression | s_b_com)
	    if [ $# -eq 6 ]; then
		compression_type=$6
		data='<CompressionConfiguration xmlns="http://s3.amazonaws.com/doc/2006-03-01/"><Type>'$compression_type'</Type></CompressionConfiguration>'
		    action_d PUT $5?compression
		else
		    usage
		fi
        ;;
	get_bucket_compression | g_b_com)
        if [ $# -eq 5 ]; then
            action_i GET $5?compression
        else
            usage
        fi
        ;;
	set_bucket_encryption | s_b_enc)
	    if [ $# -eq 6 ]; then
		Algorithm=$6
		data='<EncryptionConfiguration xmlns="http://s3.amazonaws.com/doc/2006-03-01/"><Algorithm>'$Algorithm'</Algorithm></EncryptionConfiguration>'
		    action_d PUT $5?encryption
		else
		    usage
		fi
        ;;
	get_bucket_encryption | g_b_enc)
        if [ $# -eq 5 ]; then
            action_i GET $5?encryption
        else
            usage
        fi
        ;;
    set_bucket_acl | s_b_a)
        if [ $# -eq 8 ]; then
        bucket=$5
        case "$6" in
            u|U)
			typestring='<Grantee xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:type="CanonicalUser"><ID>'${7}'</ID><DisplayName>'${7}'</DisplayName></Grantee>'
		;;
		    g|G)
		    typestring='<Grantee xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:type="Group"><URI>http://acs.amazonaws.com/groups/global/AllUsers</URI></Grantee>'
		;;
	*)	
          echo	"wrong user_type"
		  exit 0
	    esac
        case "$8" in
            r|R)
            aclstring='<Grant>'${typestring}'<Permission>READ</Permission></Grant>'
        ;;
            w|W)
    		aclstring='<Grant>'${typestring}'<Permission>WRITE</Permission></Grant>'
        ;;	
		    rw|RW)
			aclstring='<Grant>'${typestring}'<Permission>READ</Permission></Grant>''<Grant>'${typestring}'<Permission>WRITE</Permission></Grant>'
		;;
		*)	
          echo	"wrong user_type"
		  exit 0
	    esac
		aclpre='<AccessControlPolicy xmlns="http://s3.amazonaws.com/doc/2006-03-01/"><Owner><ID>'${3}'</ID><DisplayName>'${3}'</DisplayName></Owner><AccessControlList>'
		aclsub='<Grant><Grantee xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:type="CanonicalUser"><ID>'${3}'</ID><DisplayName>'${3}'</DisplayName></Grantee><Permission>FULL_CONTROL</Permission></Grant></AccessControlList></AccessControlPolicy>'
		data=${aclpre}${aclstring}${aclsub}
	    action_d PUT $5?acl
        else
            usage
        fi
        ;;
    get_bucket_version | g_b_ver)
        if [ $# -eq 5 ]; then
            action_i GET $5?versioning
        else
            usage
        fi
        ;;
    set_bucket_version | s_b_ver)
        if [ $# -eq 6 ]; then
		vStatus=$6
		data='<VersioningConfiguration xmlns="http://s3.amazonaws.com/doc/2006-03-01/"><Status>'$vStatus'</Status></VersioningConfiguration>'
        action_d PUT $5?versioning
        else
            usage
        fi
        ;;
    get_bucket_lifecycle | g_b_lc)
        if [ $# -eq 5 ]; then
            action_i GET $5?lifecycle
        else
            usage
        fi
        ;;
    set_bucket_lifecycle | s_b_lc)
        if [ $# -eq 6 ]; then
            action_T PUT $5?lifecycle $6
        else
            usage
        fi
        ;;
    delete_bucket_lifecycle | d_b_lc)
        if [ $# -eq 5 ]; then
            action_i DELETE $5?lifecycle
        else
            usage
        fi
        ;;
    list_object_versions | l_o_ver)
        if [ $# -eq 6 ]; then
        list_object_versions GET $5 $6
        else
            usage
        fi
        ;;
    copy_object | copy_o)
        if [ $# -eq 6 ]; then
        copy_object PUT $5 $6 
        else
            usage
        fi
        ;;	
    get_object_tag|g_o_tag)
        if [ $# -eq 6 ]; then
        action_i GET $5/$6 tagging
        else
            usage
        fi
        ;;
    delete_object_tag|del_o_tag)
        if [ $# -eq 6 ]; then
            action_i DELETE $5/$6?tagging
        else
            usage
        fi
        ;;
    put_object_tag|p_o_tag)
        if [ $# -eq 6 ]; then
            action_T PUT $5?tagging $6
        else
            usage
        fi
        ;;   
    post_object|p_o)
        if [ $# -eq 6 ]; then
            post_object $5 $6
        else
            usage
        fi
        ;;                
    *)
        usage
        RETVAL=2
esac
