# Cognee Patches

Custom patches applied to pip-installed Cognee packages. These must be re-applied after any `pip install --upgrade cognee` or `uv sync`.

## Package Versions

- **cognee**: 0.5.5
- **cognee-community-hybrid-adapter-falkor**: 0.2.4
- **Venv**: `/home/user/services/memory/cognee/.venv` (Python 3.11)

## Patches

### 1. `falkor_adapter.py` (cognee-community-hybrid-adapter-falkor)

**File**: `cognee_community_hybrid_adapter_falkor/falkor_adapter.py`

**What it does:**
- Adds `ensure_vector_index()` method: synchronous, idempotent helper that checks whether a FalkorDB vector index exists for a given label/property and creates it if missing. Caches verified indexes per adapter lifetime to avoid redundant checks.
- Calls `ensure_vector_index()` at the end of `create_data_points()` for every embeddable property after writing nodes.
- Calls `ensure_vector_index()` at the end of `add_node()` for every vector property in the metadata index_fields.
- Wraps `graph.list_indices()` in `has_vector_index()` with try/except so it returns `False` instead of crashing when the graph has no indices yet.

**Why**: Without this, the cognify pipeline writes vector embeddings to nodes but never creates the FalkorDB vector index, so `search()` fails with "No vector index found".

### 2. `get_llm_client.py` (cognee)

**File**: `cognee/infrastructure/llm/structured_output_framework/litellm_instructor/llm/get_llm_client.py`

**What it does:**
- Adds `endpoint=llm_config.llm_endpoint` to the `GenericAPIAdapter()` call for the CUSTOM LLM provider (line ~141).

**Why**: Without this, the CUSTOM provider ignores `LLM_ENDPOINT` from config, so all LLM calls go to the default LiteLLM endpoint instead of the configured local endpoint.

## How to Re-Apply After Upgrade

### Quick (copy patched files):
```bash
./apply-patches.sh
```

### Manual (individual files):
```bash
SITE=~/services/memory/cognee/.venv/lib/python3.11/site-packages

# falkor_adapter.py
cp ~/shared/cognee-patches/falkor_adapter.py.patched \
   $SITE/cognee_community_hybrid_adapter_falkor/falkor_adapter.py

# get_llm_client.py
cp ~/shared/cognee-patches/get_llm_client.py.patched \
   $SITE/cognee/infrastructure/llm/structured_output_framework/litellm_instructor/llm/get_llm_client.py
```

### Using diff patches (if the upstream changed and full-file copy breaks):
```bash
cd /home/user/services/memory/cognee/.venv/lib/python3.11/site-packages

patch -p1 < ~/shared/cognee-patches/falkor_adapter.patch
patch -p1 < ~/shared/cognee-patches/get_llm_client.patch
```

## Files in This Directory

| File | Purpose |
|---|---|
| `falkor_adapter.patch` | Unified diff for falkor_adapter.py |
| `falkor_adapter.py.patched` | Full patched file (copy-replace) |
| `get_llm_client.patch` | Unified diff for get_llm_client.py |
| `get_llm_client.py.patched` | Full patched file (copy-replace) |
| `apply-patches.sh` | Script to re-apply all patches |

## Notes

- If upgrading to a new Cognee version, check whether these fixes were merged upstream before re-applying.
- The `.patch` files were diffed against the uv cache originals for v0.5.5 / v0.2.4. If the upstream code changed significantly, the patches may not apply cleanly -- use the `.patched` files as reference and port the changes manually.
- Patch date: 2026-03-31
