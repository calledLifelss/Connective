# Keep the gomobile-bound natives and their entry points (combined.aar
# carries connective.mobile + connective.libbox plus the go.Seq bridge).
-keep class connective.** { *; }
-keep class go.** { *; }
# org.json is Android-framework provided; no rules needed.
