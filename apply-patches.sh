#!/bin/bash
# Re-apply Cognee patches after pip/uv upgrade
# Cognee v0.5.7 + cognee-community-hybrid-adapter-falkor v0.2.4
# Updated: 2026-04-05
set -euo pipefail

VENV="/home/user/services/memory/cognee/.venv"
PATCHES="/home/user/shared/cognee-patches"
SITE="$VENV/lib/python3.11/site-packages"

echo "=== Applying Cognee patches ==="

# 1. falkor_adapter.py — ensure_vector_index + has_vector_index try/except
# The community adapter needs these for FalkorDB vector index creation
FALKOR_DST="$SITE/cognee_community_hybrid_adapter_falkor/falkor_adapter.py"
if [ -f "$FALKOR_DST" ]; then
    cp "$PATCHES/falkor_adapter.py.patched" "$FALKOR_DST"
    echo "[OK] falkor_adapter.py patched (full file copy — community adapter)"
else
    echo "[WARN] $FALKOR_DST not found"
fi

# 2. get_llm_client.py — endpoint= for CUSTOM provider
# FIXED UPSTREAM in v0.5.7 — no longer needed
echo "[SKIP] get_llm_client.py — fixed upstream in v0.5.7"

# 3. LiteLLMEmbeddingEngine.py — skip dimensions for hosted_vllm
# vLLM doesn't support matryoshka dimension reduction, but we need
# EMBEDDING_DIMENSIONS in config for FalkorDB vector index size
EMBED_DST="$SITE/cognee/infrastructure/databases/vector/embeddings/LiteLLMEmbeddingEngine.py"
if [ -f "$EMBED_DST" ]; then
    if grep -q 'not self.model.startswith("hosted_vllm/")' "$EMBED_DST"; then
        echo "[OK] LiteLLMEmbeddingEngine.py already patched"
    elif grep -q 'if self.dimensions is not None:' "$EMBED_DST"; then
        sed -i '/# Pass through target embedding dimensions when supported/{
            N
            s|if self.dimensions is not None:|# Skip for hosted_vllm — vLLM endpoints don.t support matryoshka\n                    if self.dimensions is not None and not self.model.startswith("hosted_vllm/"):|
        }' "$EMBED_DST"
        echo "[OK] LiteLLMEmbeddingEngine.py patched (sed — dimensions skip)"
    else
        echo "[WARN] LiteLLMEmbeddingEngine.py — patch target not found, check manually"
    fi
else
    echo "[WARN] $EMBED_DST not found"
fi

# 13. Anthropic adapter — 10min streaming timeout → 600s
# AsyncAnthropic default httpx timeout (10min) kills long cognify structured output calls
ADAPTER_DST="$SITE/cognee/infrastructure/llm/structured_output_framework/litellm_instructor/llm/anthropic/adapter.py"
if [ -f "$ADAPTER_DST" ]; then
    if grep -q 'httpx.Timeout' "$ADAPTER_DST"; then
        echo "[OK] anthropic/adapter.py already patched (timeout)"
    else
        # Add httpx import after anthropic import
        sed -i '/^import anthropic$/a import httpx' "$ADAPTER_DST"
        # Replace AsyncAnthropic constructor to add timeout
        sed -i 's|anthropic.AsyncAnthropic(api_key=self.api_key)|anthropic.AsyncAnthropic(\n                api_key=self.api_key,\n                timeout=httpx.Timeout(timeout=600.0),\n            )|' "$ADAPTER_DST"
        echo "[OK] anthropic/adapter.py patched (600s timeout)"
    fi
else
    echo "[WARN] $ADAPTER_DST not found"
fi

# 14. extract_graph_from_data — concurrency limiter (semaphore=5)
# Without this, asyncio.gather fires ALL chunks simultaneously, instantly hitting rate limits
GRAPH_DST="$SITE/cognee/tasks/graph/extract_graph_from_data.py"
if [ -f "$GRAPH_DST" ]; then
    if grep -q 'Semaphore' "$GRAPH_DST"; then
        echo "[OK] extract_graph_from_data.py already patched (semaphore)"
    else
        # Replace the raw asyncio.gather with a semaphore-throttled version
        python3 -c "
import re
with open('$GRAPH_DST', 'r') as f:
    content = f.read()
old = '''    else:
        chunk_graphs = await asyncio.gather(
            *[
                extract_content_graph(
                    chunk.text, graph_model, custom_prompt=custom_prompt, **kwargs
                )
                for chunk in non_dlt_chunks
            ]
        )'''
new = '''    else:
        # Limit concurrency to avoid rate-limiting on API providers
        _sem = asyncio.Semaphore(5)

        async def _throttled_extract(chunk):
            async with _sem:
                return await extract_content_graph(
                    chunk.text, graph_model, custom_prompt=custom_prompt, **kwargs
                )

        chunk_graphs = await asyncio.gather(
            *[_throttled_extract(chunk) for chunk in non_dlt_chunks]
        )'''
content = content.replace(old, new)
with open('$GRAPH_DST', 'w') as f:
    f.write(content)
"
        if grep -q 'Semaphore' "$GRAPH_DST"; then
            echo "[OK] extract_graph_from_data.py patched (semaphore=5)"
        else
            echo "[WARN] extract_graph_from_data.py — patch target not found, check manually"
        fi
    fi
else
    echo "[WARN] $GRAPH_DST not found"
fi

echo "=== Done ==="
