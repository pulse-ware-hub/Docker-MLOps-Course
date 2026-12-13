docker container run -d --name fuite \
  -e API_KEY=ceci-est-un-secret \
  qdrant/qdrant:v1.18.2

docker inspect fuite | jq '.[0].Config.Env'
docker container rm -f fuite