export OPENAI_API_KEY=x
export MODEL_NAME="Qwen/Qwen3.5-27B"
export API_URL="http://gx10-96b6:8000/v1/chat/completions"

curl -N $API_URL \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $OPENAI_API_KEY" \
  -d '{
    "model": "'${MODEL_NAME}'",
    "messages": [
      {
        "role": "system",
        "content": "You are a helpful assistant."
      },
      {
        "role": "user",
        "content": "Hello!"
      }
    ],
    "stream": true
  }'

