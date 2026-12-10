import '../entities/ai_prompt.dart';

abstract interface class AiRepository {
  /// Mengalirkan potongan jawaban model. Kegagalan dilempar sebagai `Failure`
  /// (`MissingApiKeyFailure`, `QuotaFailure`, `AiFailure`, `NetworkFailure`).
  Stream<String> streamReply(AiPrompt prompt);
}
