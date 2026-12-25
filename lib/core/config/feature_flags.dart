/// Switches for whole features that are built but not shipped.
library;

/// Puntok, the short-clip feed. Off: no nav tab, no Create-sheet row, no
/// profile tab, no clip cards in any wall, and every `/puntok` route sends the
/// traveller home. The code stays in place — flip this to bring it all back.
const kPuntokEnabled = false;

/// The "AI plan" chip on trip cards (`planMode == PlanMode.ai`). Off: beside
/// the "Ai ทริป" tab it read as "this is an AI trip", which is a different
/// question. The chip itself stays built — flip this to show it again.
const kAiPlanChipEnabled = false;
