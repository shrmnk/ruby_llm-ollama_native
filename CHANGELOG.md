# Changelog

## 0.1.0 (unreleased)

- Validation fixes D1-D4 (15 Dec 2026, fix branch off integration head
  `13a812f`): `thinking_off_control` implemented so
  `with_thinking(false)` sends `think: false` (proven live, no
  `thinking` field returned); `dimensions:` passed through to the
  daemon (512-float vectors proven live); README finalised for the
  integrated branch; id-less wire tool calls get synthesized
  position-based ids. Contract amendments I11-I14. Full `rake` green:
  244 examples, 0 failures (235 baseline + 9 new), RuboCop clean
  (37 files), Flay 0, ArchSpec passed. Independent re-validation still
  owed; gemspec placeholders (D5) replaced for the public GitHub repo; RubyGems publishing has NOT happened.

- Integration (coordinator, 15 Dec 2026): Slices 1-5 merged with `--no-ff`
  in order (core, streaming, tools, models, media) onto the Step 0
  skeleton. Two merge conflicts resolved preserving both sides
  (`media.rb` plain-text/media union; smoke spec union of all five
  slices' assertions). Full `rake` green: 235 examples, 0 failures,
  RuboCop clean (36 files), Flay 0, ArchSpec passed. Contract
  amendments I1-I10 recorded in `CONTRACT.md`. Live-spec assertions
  relaxed only where they asserted model wording instead of wire
  format. The gem remains unpublished, unpushed, on the integration
  branch; independent validation is still owed.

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
