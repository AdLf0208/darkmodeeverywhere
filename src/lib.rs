//! Dark Mode Everywhere — darken GUI panels on the client.
//!
//! The pure divisor-to-alpha rule lives in [`runtime`], with no `mod_api` types.

mod runtime;

use mod_api::{self, ClientHost, Hooks, ScreenRenderPostEvent};
use runtime::{DARK_KEY, DarkMode, panel_rect};

#[derive(Default)]
struct Mod;

#[mod_api::horizon_mod]
impl Hooks for Mod {
    /// Once a frame after the open screen draws itself, shade its container panel.
    fn screen_render_post(&self, _host: &dyn ClientHost, event: &mut ScreenRenderPostEvent<'_>) {
        let Some(rect) = panel_rect(event.screen.rect) else {
            return;
        };
        let mode = DarkMode::from_lang_key(DARK_KEY).unwrap_or(DarkMode::Dark);
        event.draw.fill(rect, mode.overlay_argb());
    }
}
