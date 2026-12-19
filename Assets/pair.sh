#!/bin/bash
set -eu
umask 077
cd "$1"
ip="$2"
openssl=/usr/bin/openssl
trap 'rm -f ca.key ca.pem leaf.key leaf.csr leaf.pem ext.cnf ca.cnf' EXIT
cat > ca.cnf <<CONF
[req]
distinguished_name=dn
prompt=no
x509_extensions=ca
[dn]
CN=Crosscourt Local $3
[ca]
basicConstraints=critical,CA:TRUE,pathlen:0
keyUsage=critical,keyCertSign,cRLSign
subjectKeyIdentifier=hash
CONF
cat >ext.cnf <<CONF
basicConstraints=critical,CA:FALSE
keyUsage=critical,digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
subjectAltName=IP:$ip
authorityKeyIdentifier=keyid
CONF
$openssl req -new -x509 -newkey rsa:2048 -nodes -sha256 -days 90 -config ca.cnf -keyout ca.key -out ca.pem
$openssl req -new -newkey rsa:2048 -nodes -subj "/CN=$ip" -keyout leaf.key -out leaf.csr
$openssl x509 -req -in leaf.csr -CA ca.pem -CAkey ca.key -set_serial 2 -days 89 -sha256 -extfile ext.cnf -out leaf.pem
$openssl x509 -in ca.pem -outform der -out Public/Crosscourt.cer
$openssl pkcs12 -export -out server.p12 -inkey leaf.key -in leaf.pem -passout env:PASS
