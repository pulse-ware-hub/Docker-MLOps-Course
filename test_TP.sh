docker compose up -d
docker compose ps

docker compose logs api | head -n 20


curl -s -X POST http://localhost:8000/index | jq
curl -s -X POST http://localhost:8000/search \
  -H "Content-Type: application/json" \
  -d '{"query": "la voiture electrique en ville", "limit": 3}' | jq

docker compose down
docker compose up -d 
sleep 15
curl -s -X POST http://localhost:8000/search \
  -H "Content-Type: application/json" \
  -d '{"query": "la voiture electrique en ville", "limit": 3}' | jq


  docker compose down