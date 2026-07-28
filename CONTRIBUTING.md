# Contributing

Keep `ghostty-blackhole/` read-only. BlackHole Trash contributions use
Apache-2.0, while derived Metal files must retain the s13k copyright/MIT
notice. Update `PORTING_NOTES.md` for meaningful shader changes.

Build after each phase. Add tests for transaction safety and shared lens
behavior before changing drag or renderer order. Do not introduce private
Finder/Dock APIs, global pointer control, shell deletion, or claims unsupported
by a real capture/profile.
