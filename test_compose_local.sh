docker compose -f compose.local.yaml --profile digest-local up -d --wait


curl -s -X POST http://localhost:8000/index | jq
curl -s -X POST http://localhost:8000/digest \
  -H "Content-Type: application/json" \
  -d '{"query": "la voiture electrique en ville", "limit": 3}' | jq