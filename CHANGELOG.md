# Changelog

## 0.1.0 (unreleased)

- Skeleton only: provider registration for `:ollama_native`, native protocol
  subclassing `RubyLLM::Protocol` directly, and `CONTRACT.md` freezing the
  seam signatures and wire decisions. Every protocol seam raises
  `NotImplementedError`. No chat, streaming, tool, embedding, or model-listing
  behaviour is implemented yet.
- Slice 5: native media rendering (`render_role`, `render_message`,
  `render_content`, image/text `supported_attachment?`) — images as base64
  in the message `images` array, proven live against Ollama 0.40.21 /
  `gemma4:12b-mlx`; audio stays excluded, shape unproven. Token counting
  and tokenization declared explicitly unsupported after probing nine
  endpoint candidates (all HTTP 404); the seams raise `RubyLLM::Error`.
  Explicitly-unsupported declarations verified for compaction, judging,
  speech, transcription, image/video generation, moderation, reranking,
  OCR, caching, batches, file uploads, and provider tools. Docs
  foundation: full README draft, configuration, coverage/limitations,
  and examples docs. Chat, streaming, tools, model listing, and
  embeddings still pending with their owning slices.
