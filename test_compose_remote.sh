docker compose -f compose.remote.yaml --profile digest-remote up -d
curl -s -X POST http://localhost:8000/index | jq
curl -s -X POST http://localhost:8000/digest \
  -H "Content-Type: application/json" \
  -d '{"query": "la voiture electrique en ville", "limit": 3}' | jq