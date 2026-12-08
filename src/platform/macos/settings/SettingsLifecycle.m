#import "SettingsBridge.h"
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#include "preferences_state.h"
#include "preferences_notice.h"
#include "preferences_model_cover.h"
#include "bongo_cat/preferences.h"
#include "runtime.h"

extern void *bc_settings_create(void *backend);
extern void bc_settings_release(void *controller);
extern void bc_settings_show(void *controller, int page);
extern void bc_settings_hide(void *controller);
extern void bc_settings_refresh(void *controller);
extern void bc_settings_invalidate_cover(void *controller, const char *path);
extern void bc_settings_notice(void *controller, const char *message);
extern void bc_settings_progress(void *controller, const char *model, float progress);

void bongo_cat_macos_apply_corners(BongoCatApp *app) {
    NSWindow *window = (__bridge NSWindow *)SDL_GetPointerProperty(
        SDL_GetWindowProperties(app->window), SDL_PROP_WINDOW_COCOA_WINDOW_POINTER, NULL);
    NSView *view = window.contentView;
    if (app->settings.window.round_corners) {
        view.wantsLayer = YES;
        view.layer.cornerRadius = MIN(NSWidth(view.bounds), NSHeight(view.bounds)) *
            app->settings.window.corner_percent / 100.0;
        view.layer.masksToBounds = YES;
    } else if (view.layer.cornerRadius > 0) {
        view.layer.cornerRadius = 0;
        view.layer.masksToBounds = NO;
    }
}

BongoCatPreferences *bongo_cat_preferences_create(BongoCatApp *app) {
    BongoCatPreferences *p = calloc(1, sizeof(*p));
    if (!p) return NULL;
    p->app = app;
    p->import_dialog = bongo_cat_preferences_import_create();
    return p;
}
static void ensure_controller(BongoCatPreferences *p) {
    if (p->native_settings) return;
    BCSettingsBackend *backend = [[BCSettingsBackend alloc] init];
    backend.context = p;
    p->native_settings = bc_settings_create((__bridge void *)backend);
    [backend release];
}
void bongo_cat_preferences_destroy(BongoCatPreferences *p) {
    if (!p) return;
    bongo_cat_preferences_import_destroy(p->import_dialog);
    if (p->native_settings) bc_settings_release(p->native_settings);
    free(p);
}
void bongo_cat_preferences_show(BongoCatPreferences *p) {
    if (!p) return;
    ensure_controller(p);
    p->visible = true;
    if (p->app->smoke_preference_page >= 0) p->page = p->app->smoke_preference_page;
    bc_settings_show(p->native_settings, p->page);
    bongo_cat_app_request_nearby_model_refresh(p->app);
}
void bongo_cat_preferences_close(BongoCatPreferences *p) {
    if (!p || !p->visible) return;
    p->visible = false;
    p->shortcut_recording = false;
    bc_settings_hide(p->native_settings);
}
bool bongo_cat_preferences_visible(const BongoCatPreferences *p) { return p && p->visible; }
bool bongo_cat_preferences_needs_frame(BongoCatPreferences *p) { return p && p->visible && (p->render_dirty || p->model_load_visual_active); }
void bongo_cat_preferences_input_begin(BongoCatPreferences *p) { (void)p; }
void bongo_cat_preferences_input_end(BongoCatPreferences *p) { (void)p; }
bool bongo_cat_preferences_event(BongoCatPreferences *p, const SDL_Event *event) {
    return p && bongo_cat_preferences_import_event(p->import_dialog,p->app,event);
}
bool bongo_cat_preferences_shortcuts_blocked(const BongoCatPreferences *p) {
    return p && (p->shortcut_recording || SDL_GetTicksNS() < p->shortcut_suppress_until_ns);
}
void bongo_cat_preferences_render(BongoCatPreferences *p) {
    if (!p || !p->visible) return;
    if (p->model_load_visual_active) {
        bool data_dirty = p->render_dirty;
        float progress = bongo_cat_preferences_model_visual_progress(p, p->model_load_visual_id);
        p->render_dirty = data_dirty;
        bc_settings_progress(p->native_settings, p->model_load_visual_id, progress);
        if (p->model_loading) return;
    } else if (p->render_dirty) {
        bc_settings_progress(p->native_settings, "", 1);
    }
    bool busy = bongo_cat_preferences_import_is_open(p->import_dialog) || bongo_cat_app_model_refresh_busy(p->app);
    if (!p->render_dirty && busy == p->native_busy && p->native_settings_hash == p->app->settings_observed_hash &&
        p->native_session_hash == p->app->session_observed_hash) return;
    p->native_busy = busy;
    p->native_settings_hash = p->app->settings_observed_hash;
    p->native_session_hash = p->app->session_observed_hash;
    p->render_dirty = false;
    bc_settings_refresh(p->native_settings);
}
void bongo_cat_preferences_invalidate(BongoCatPreferences *p) { if (p) p->render_dirty = true; }
void bongo_cat_preferences_models_changed(BongoCatPreferences *p) {
    if (p && p->native_settings) bc_settings_invalidate_cover(p->native_settings, NULL);
    bongo_cat_preferences_invalidate(p);
}
bool bongo_cat_preferences_model_cover_reload(BongoCatApp *app,const char *path) {
    BongoCatPreferences *p = app->preferences;
    if (p && p->native_settings) bc_settings_invalidate_cover(p->native_settings, path);
    return true;
}
void bongo_cat_preferences_notice_show(BongoCatApp *app,const char *message,bool error) {
    (void)error;
    if (!app || !app->preferences || !message) return;
    ensure_controller(app->preferences);
    bc_settings_notice(app->preferences->native_settings, message);
}
bool bongo_cat_preferences_open_model_import(BongoCatPreferences *p, SDL_Window *parent) {
    return p && bongo_cat_preferences_import_open(p->import_dialog,parent ? parent : p->app->window);
}
void bongo_cat_preferences_request_model_import(BongoCatPreferences *p) {
    bongo_cat_preferences_open_model_import(p,NULL);
}
