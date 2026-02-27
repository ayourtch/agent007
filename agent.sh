#!/bin/bash

export API_KEY=x
export MODEL_NAME="Qwen/Qwen3.5-27B"
export API_URL="http://gx10-96b6:8000/v1/chat/completions"

#export API_URL="http://127.0.0.1:11434/v1/chat/completions"
#export MODEL_NAME="glm-4.6:cloud"
export CONVERSATION_FILE="conversation.json"

rm ${CONVERSATION_FILE} || true

# Check if conversation file exists, create if not
if [[ ! -f "$CONVERSATION_FILE" ]]; then
    echo "" > "$CONVERSATION_FILE"
    cat >> "$CONVERSATION_FILE" << EOF
{
  "model": "${MODEL_NAME}",
EOF
    cat >> "$CONVERSATION_FILE" << 'EOF'
  "messages": [
    {
      "role": "system",
      "content": "You are a helpful assistant."
    }
  ],
EOF
    cat >> "$CONVERSATION_FILE" << EOF
  "tools": [
    {
      "type": "function",
      "function": {
        "name": "get_horoscope",
        "description": "Get today's horoscope for an astrological sign.",
        "parameters": {
            "type": "object",
            "properties": {
                "sign": {
                    "type": "string",
                    "description": "An astrological sign like Taurus or Aquarius"
                }
            },
            "required": ["sign"]
        }
      }
    }
 ],
EOF
    cat >> "$CONVERSATION_FILE" << 'EOF'
  "logprobs": true,
  "top_logprobs": 5,
  "stream": true
}
EOF
fi

cat $CONVERSATION_FILE

echo "=== AI Agent (Ctrl+C to exit) ==="
echo "Current conversation: $(jq '.messages | length' "$CONVERSATION_FILE") messages"
echo ""

while true; do
    # Get user input
    echo -n "You: "
    read -r USER_INPUT
    
    # Exit if empty input
    if [[ -z "$USER_INPUT" ]]; then
        echo "Goodbye!"
        exit 0
    fi
    
    # Add user message to conversation
    jq --arg content "$USER_INPUT" \
       '.messages += [{"role": "user", "content": $content}]' \
       "$CONVERSATION_FILE" > "${CONVERSATION_FILE}.tmp" && \
    mv "${CONVERSATION_FILE}.tmp" "$CONVERSATION_FILE"
    
    echo -n "Assistant: "
    
    # Create temp files
    RESPONSE_FILE=$(mktemp)
    RAW_FILE=$(mktemp)
    
    # Make streaming request and save raw output
    curl -v -N -s  "$API_URL" \
        -H "Content-Type: application/json" \
        -H "Authorization: Bearer $API_KEY" \
        -d "@$CONVERSATION_FILE" | tee x.txt |  while read -r line; do 
               # Output raw line for debugging, if needed
               echo "$line" >&2; 
               DATA="${line#data: }"; 
               # Skip done marker
               if [[ "$DATA" == "[DONE]" ]]; then
                  break
               fi
               CHUNK="$(echo -n "$DATA" | jq '(.choices[0].delta.content | select(. != "")) // .choices[0].delta.reasoning // empty')" ; 
               echo -n $CHUNK | jq -j >&2; 
               echo "${line}"; 
            done > "$RAW_FILE"
    cat $RAW_FILE

    
    # Process the raw output line by line
    while IFS= read -r line || [[ -n "$line" ]]; do
        # Skip empty lines
        [[ -z "$line" ]] && continue
        
        # Parse streaming response (SSE format: data: {...})
        if [[ "$line" == data:* ]]; then
            # Remove "data: " prefix
            DATA="${line#data: }"
            
            # Skip done marker
            if [[ "$DATA" == "[DONE]" ]]; then
                break
            fi
            
            # Extract content from the response
            CHUNK=$(echo "$DATA" | jq '.choices[0].delta.content // empty' 2>/dev/null)
            if [[ -n "$CHUNK" ]]; then
                echo -n $CHUNK | jq -j  >> "$RESPONSE_FILE"
            fi
        fi
    done < "$RAW_FILE"
    
    echo ""
    echo ""
    
    # Read accumulated response
    RESPONSE=$(cat "$RESPONSE_FILE" 2>/dev/null || echo "")
    
    # Cleanup temp files
    rm -f "$RESPONSE_FILE" "$RAW_FILE"
    # echo "RAW file: $RAW_FILE"
    # echo "RESPONSE file: $RESPONSE_FILE"
    
    # Add assistant response to conversation (if we got one)
    if [[ -n "$RESPONSE" ]]; then
        jq --arg content "$RESPONSE" \
           '.messages += [{"role": "assistant", "content": $content}]' \
           "$CONVERSATION_FILE" > "${CONVERSATION_FILE}.tmp" && \
        mv "${CONVERSATION_FILE}.tmp" "$CONVERSATION_FILE"
        
        echo "✓ Conversation saved"
    fi
    
    echo ""
done
