# Changelog

## 0.1.0 (unreleased)

- Skeleton only: provider registration for `:ollama_native`, native protocol
  subclassing `RubyLLM::Protocol` directly, and `CONTRACT.md` freezing the
  seam signatures and wire decisions. Every protocol seam raises
  `NotImplementedError`. No chat, streaming, tool, embedding, or model-listing
  behaviour is implemented yet.
