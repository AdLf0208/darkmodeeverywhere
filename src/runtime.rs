//! Pure GUI-darkening rule for Dark Mode Everywhere.
//!
//! Upstream `dark_position_tex.fsh` divides neutral GUI colours by its
//! `DivideFactor` (5.5 in the shipped shader) and eases the divisor toward 1.0
//! for saturated colours. Horizon's `DrawContext::fill` composites a
//! straight-alpha black quad over the screen panel, so a mode's divisor becomes
//! `alpha = round(255 * (1 - 1 / divisor))`. The module holds no `mod_api`
//! types, which keeps the rule testable on its own.

/// Upstream `DivideFactor` of the shipped dark fragment shader.
pub const DARK_DIVIDE_FACTOR: f32 = 5.5;

/// The jar's `en_us.json` lang key naming the default dark mode.
pub const DARK_KEY: &str = "gui.darkmodeeverywhere.dark_mode";

/// The five GUI shading modes the jar's lang file names.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum DarkMode {
    /// Default darkening: upstream's `DivideFactor = 5.5`.
    Dark,
    /// No darkening (divisor 1.0, transparent overlay).
    Light,
    /// Stepped darkening tiers beside the default.
    PerfectDark,
    /// Stepped darkening tiers beside the default.
    LessPerfectDark,
    /// Stepped darkening tiers beside the default.
    ToastedLight,
}

impl DarkMode {
    /// Resolves a mode from the jar's lang key for it.
    #[must_use]
    pub fn from_lang_key(key: &str) -> Option<Self> {
        match key {
            "gui.darkmodeeverywhere.dark_mode" => Some(Self::Dark),
            "gui.darkmodeeverywhere.light_mode" => Some(Self::Light),
            "gui.darkmodeeverywhere.perfect_dark" => Some(Self::PerfectDark),
            "gui.darkmodeeverywhere.less_perfect_dark" => Some(Self::LessPerfectDark),
            "gui.darkmodeeverywhere.toasted_light" => Some(Self::ToastedLight),
            _ => None,
        }
    }

    /// The shader divisor this mode applies to neutral GUI pixels.
    #[must_use]
    pub fn divide_factor(self) -> f32 {
        match self {
            Self::Dark => DARK_DIVIDE_FACTOR,
            Self::Light => 1.0,
            Self::PerfectDark => 15.0,
            Self::LessPerfectDark => 3.0,
            Self::ToastedLight => 1.5,
        }
    }

    /// Straight-alpha black overlay matching this mode's divisor.
    #[must_use]
    pub fn overlay_argb(self) -> u32 {
        overlay_argb(self)
    }
}

/// Converts a mode's divisor into the `0xAARRGGBB` black overlay colour.
///
/// A divisor of 1.0 darkens nothing, so its alpha is zero.
#[must_use]
pub fn overlay_argb(mode: DarkMode) -> u32 {
    let alpha = 255.0 * (1.0 - 1.0 / mode.divide_factor());
    let alpha = alpha.round().clamp(0.0, 255.0) as u32;
    alpha << 24
}

/// Returns the GUI panel rectangle when it is finite and has positive area.
#[must_use]
pub fn panel_rect(rect: [f32; 4]) -> Option<[f32; 4]> {
    let [x, y, w, h] = rect;
    (x.is_finite() && y.is_finite() && w.is_finite() && h.is_finite() && w > 0.0 && h > 0.0)
        .then_some(rect)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn dark_mode_alpha_matches_upstream_divide_factor() {
        // 255 * (1 - 1/5.5) = 208.636... -> 209 (0xD1).
        assert_eq!(DarkMode::Dark.overlay_argb(), 0xD1_00_00_00);
        assert_eq!(overlay_argb(DarkMode::Dark), 0xD1_00_00_00);
    }

    #[test]
    fn light_mode_draws_no_overlay_and_darker_modes_are_monotonic() {
        assert_eq!(DarkMode::Light.overlay_argb(), 0x00_00_00_00);
        let light = (DarkMode::ToastedLight.overlay_argb() >> 24) & 0xFF;
        let dark = (DarkMode::Dark.overlay_argb() >> 24) & 0xFF;
        let perfect = (DarkMode::PerfectDark.overlay_argb() >> 24) & 0xFF;
        assert!(light < dark && dark < perfect, "{light} {dark} {perfect}");
        assert_eq!(DarkMode::ToastedLight.overlay_argb(), 0x55_00_00_00);
        assert_eq!(DarkMode::LessPerfectDark.overlay_argb(), 0xAA_00_00_00);
        assert_eq!(DarkMode::PerfectDark.overlay_argb(), 0xEE_00_00_00);
    }

    #[test]
    fn lang_keys_map_to_the_five_jar_modes() {
        assert_eq!(DarkMode::from_lang_key(DARK_KEY), Some(DarkMode::Dark));
        assert_eq!(
            DarkMode::from_lang_key("gui.darkmodeeverywhere.light_mode"),
            Some(DarkMode::Light)
        );
        assert_eq!(
            DarkMode::from_lang_key("gui.darkmodeeverywhere.perfect_dark"),
            Some(DarkMode::PerfectDark)
        );
        assert_eq!(
            DarkMode::from_lang_key("gui.darkmodeeverywhere.less_perfect_dark"),
            Some(DarkMode::LessPerfectDark)
        );
        assert_eq!(
            DarkMode::from_lang_key("gui.darkmodeeverywhere.toasted_light"),
            Some(DarkMode::ToastedLight)
        );
        assert_eq!(
            DarkMode::from_lang_key("gui.darkmodeeverywhere.unknown"),
            None
        );
    }

    #[test]
    fn panel_rect_rejects_empty_or_non_finite_geometry() {
        assert_eq!(
            panel_rect([10.0, 20.0, 176.0, 166.0]),
            Some([10.0, 20.0, 176.0, 166.0])
        );
        assert_eq!(panel_rect([0.0, 0.0, 0.0, 100.0]), None);
        assert_eq!(panel_rect([0.0, 0.0, f32::NAN, 100.0]), None);
        assert_eq!(panel_rect([0.0, 0.0, -1.0, 100.0]), None);
    }
}
