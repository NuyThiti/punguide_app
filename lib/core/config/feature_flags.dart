/// Switches for whole features that are built but not shipped.
library;

/// Puntok, the short-clip feed. Off: no nav tab, no Create-sheet row, no
/// profile tab, no clip cards in any wall, and every `/puntok` route sends the
/// traveller home. The code stays in place — flip this to bring it all back.
const kPuntokEnabled = false;

/// The "ยังไม่รู้จะไปไหน? สำรวจสถานที่แนะนำ" banner in the plan editor's
/// ตารางแผน. Off: hidden there only — the add-place sheet keeps its own.
const kScheduleExploreBannerEnabled = false;
