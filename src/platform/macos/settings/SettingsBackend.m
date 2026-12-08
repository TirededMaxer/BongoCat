#import "SettingsBridge.h"
#include "preferences_state.h"
#include "preferences_model_card.h"
#include "bongo_cat/preferences.h"
#include "bongo_cat/tray.h"
#include "bongo_cat/path.h"
#include "runtime.h"
#include "preferences_import_internal.h"
#include "../macos_keys.h"
#include <stdio.h>
#include <string.h>

static NSString *string(const char *s) {
    return s ? ([NSString stringWithUTF8String:s] ?: @"") : @"";
}

static char *shortcut(BongoCatShortcutPreferences *keys, NSString *name) {
    if ([name isEqual:@"cat"]) return keys->toggle_pet_visibility;
    if ([name isEqual:@"preferences"]) return keys->visible_preferences;
    if ([name isEqual:@"pass"]) return keys->pass_through;
    if ([name isEqual:@"top"]) return keys->always_on_top;
    if ([name isEqual:@"mirror"]) return keys->mirror;
    return NULL;
}

static BongoCatBehaviorShortcut *binding(BongoCatSettings *settings, const char *id, bool create) {
    for (size_t i = 0; i < settings->behavior_shortcut_count; ++i)
        if (!strcmp(settings->behavior_shortcuts[i].id, id)) return &settings->behavior_shortcuts[i];
    if (!create || settings->behavior_shortcut_count >= BONGO_CAT_BEHAVIOR_BINDING_CAP) return NULL;
    BongoCatBehaviorShortcut *item = &settings->behavior_shortcuts[settings->behavior_shortcut_count++];
    *item = (BongoCatBehaviorShortcut){0};
    snprintf(item->id, sizeof(item->id), "%s", id);
    return item;
}

@implementation BCSettingsBackend
- (NSString *)text:(NSString *)key fallback:(NSString *)fallback {
    BongoCatPreferences *p = self.context;
    if (!p) return fallback;
    return string(bongo_cat_i18n_get(p->app->i18n, key.UTF8String, fallback.UTF8String));
}
- (NSString *)keyName:(unsigned short)keyCode {
    char buffer[16];
    const char *name = bongo_cat_macos_key_name(keyCode, buffer);
    if (!name) return nil;
    if (!strncmp(name, "Key", 3) || (!strncmp(name, "Num", 3) && strlen(name) == 4)) return string(name + 3);
    NSDictionary *aliases = @{@"Return":@"Enter", @"Minus":@"-", @"Equal":@"=",
        @"LeftArrow":@"ArrowLeft", @"RightArrow":@"ArrowRight", @"UpArrow":@"ArrowUp", @"DownArrow":@"ArrowDown"};
    return aliases[string(name)] ?: string(name);
}
- (NSString *)assetRoot {
    BongoCatPreferences *p = self.context;
    return p ? string(p->app->asset_root) : @"";
}
- (NSDictionary *)options {
    BongoCatPreferences *p = self.context;
    if (!p) return @{};
    BongoCatApp *app = p->app;
    BongoCatSettings *s = &app->settings;
    BongoCatWindowState *w = &app->session.window;
    return @{@"pass":@(s->window.pass_through), @"top":@(s->window.always_on_top),
        @"hoverAvailable":@(bongo_cat_hover_available(&s->window)), @"hover":@(s->window.hide_on_hover), @"delay":@(s->window.hide_delay_seconds), @"solid":@(s->window.obs_background),
        @"color":@(s->window.obs_background_color), @"scale":@(w->scale_percent), @"opacity":@(w->opacity_percent),
        @"round":@(s->window.round_corners), @"radius":@(s->window.corner_percent), @"keep":@(s->window.keep_in_screen),
        @"random":@(s->window.random_expression), @"interval":@(s->window.random_expression_interval_seconds),
        @"mirror":@(s->model.mirror), @"mouseMirror":@(s->model.mouse_mirror), @"center":@(s->model.mouse_centered),
        @"ignore":@(s->model.ignore_mouse), @"fps":@(s->model.max_fps), @"multi":@(s->model.multiple_pets),
        @"auto":@(s->app.autostart), @"language":@(s->app.language), @"theme":@(s->app.theme),
        @"busy":@(bongo_cat_preferences_import_is_open(p->import_dialog) || bongo_cat_app_model_refresh_busy(app))};
}
- (NSDictionary *)snapshot {
    BongoCatPreferences *p = self.context;
    if (!p) return @{};
    BongoCatApp *app = p->app;
    BongoCatSettings *s = &app->settings;
    NSMutableArray *models = [NSMutableArray array], *behaviors = [NSMutableArray array];
    NSMutableDictionary *shortcuts = [NSMutableDictionary dictionary];
    for (NSString *k in @[@"cat",@"preferences",@"pass",@"top",@"mirror"])
        shortcuts[k] = string(shortcut(&s->shortcuts,k));
    for (size_t i = 0; i < app->models.count; ++i) {
        BongoCatModelEntry *e = &app->models.entries[i];
        const char *name = bongo_cat_model_name(s,e);
        NSString *path = string(e->adapter_directory);
        [models addObject:@{@"id":string(e->id), @"name":string(name),
            @"cover":[path stringByAppendingPathComponent:@"resources/cover.png"],
            @"active":@(bongo_cat_app_model_active(app,e->id)), @"managed":@(e->managed),
            @"preset":@(e->preset)}];
    }
    for (size_t i = 0; i < app->behaviors.count; ++i) {
        BongoCatBehaviorEntry *e = &app->behaviors.entries[i];
        if (e->kind != BONGO_CAT_BEHAVIOR_EXPRESSION && (e->kind != BONGO_CAT_BEHAVIOR_MOTION ||
            !bongo_cat_live2d_motion_visible(app->live2d,e->group,e->index))) continue;
        BongoCatBehaviorShortcut *b = binding(s,e->id,false);
        [behaviors addObject:@{@"id":string(e->id), @"name":string(b && b->label[0] ? b->label : e->label),
            @"expression":@(e->kind == BONGO_CAT_BEHAVIOR_EXPRESSION), @"shortcut":string(b ? b->shortcut : "")}];
    }
    return @{@"models":models, @"behaviors":behaviors, @"shortcuts":shortcuts, @"primary":string(app->session.active_model_id),
        @"options":[self options]};
}
- (NSString *)importFolders:(NSArray<NSURL *> *)folders {
    BongoCatPreferences *p = self.context;
    if (!p || !folders.count) return nil;
    const char **files = calloc(folders.count + 1, sizeof(*files));
    if (!files) return [self text:@"pages.preference.model.hints.importOutOfMemory" fallback:@"Insufficient memory"];
    for (NSUInteger i = 0; i < folders.count; ++i) files[i] = folders[i].fileSystemRepresentation;
    bool accepted = bongo_cat_macos_import_folders(p->import_dialog, p->app, files);
    free(files);
    return accepted ? nil : [self text:@"pages.preference.model.hints.importFailed" fallback:@"Model import failed"];
}
- (NSString *)apply:(NSString *)action target:(NSString *)target value:(NSString *)value {
    BongoCatPreferences *p = self.context;
    if (!p) return nil;
    BongoCatApp *app = p->app;
    BongoCatSettings *s = &app->settings;
    const char *id = target.UTF8String;
    BongoCatError error = {0};
    bool on = value.boolValue;
    float number = value.floatValue;
    if ([action isEqual:@"page"]) { p->page = value.intValue; return nil; }
    if ([action isEqual:@"record"]) {
        p->shortcut_recording = on;
        p->shortcut_suppress_until_ns = SDL_GetTicksNS() + 250000000ull;
        bongo_cat_shortcut_init(&app->shortcut_state);
        return nil;
    }
    if ([action isEqual:@"close"]) { bongo_cat_preferences_close(p); return nil; }
    if ([action isEqual:@"option"]) {
        if ([target isEqual:@"top"]) { s->window.always_on_top = on; bongo_cat_platform_set_always_on_top(&app->platform,on); }
        else if ([target isEqual:@"pass"]) s->window.pass_through = on;
        else if ([target isEqual:@"hover"]) s->window.hide_on_hover = on && bongo_cat_hover_available(&s->window);
        else if ([target isEqual:@"delay"]) s->window.hide_delay_seconds = number;
        else if ([target isEqual:@"round"]) s->window.round_corners = on;
        else if ([target isEqual:@"radius"]) s->window.corner_percent = number;
        else if ([target isEqual:@"solid"]) s->window.obs_background = on;
        else if ([target isEqual:@"color"]) s->window.obs_background_color = value.intValue;
        else if ([target isEqual:@"scale"]) {
            bongo_cat_window_cancel_wheel_animation(app); bongo_cat_window_set_scale(app,number);
        } else if ([target isEqual:@"opacity"]) {
            bongo_cat_window_cancel_wheel_animation(app); app->session.window.opacity_percent = number;
            if (!app->hover_hidden) bongo_cat_platform_set_opacity(&app->platform,number / 100);
            return nil;
        } else if ([target isEqual:@"keep"]) { s->window.keep_in_screen = on; if (on) bongo_cat_window_clamp_to_display(app); }
        else if ([target isEqual:@"random"]) { s->window.random_expression = on; bongo_cat_random_expression_reset(app); }
        else if ([target isEqual:@"interval"]) { s->window.random_expression_interval_seconds = number; bongo_cat_random_expression_reset(app); }
        else if ([target isEqual:@"mirror"]) s->model.mirror = on;
        else if ([target isEqual:@"mouseMirror"]) s->model.mouse_mirror = on;
        else if ([target isEqual:@"center"]) s->model.mouse_centered = on;
        else if ([target isEqual:@"ignore"]) s->model.ignore_mouse = on;
        else if ([target isEqual:@"fps"]) s->model.max_fps = value.intValue;
        else if ([target isEqual:@"multi"]) bongo_cat_app_set_multiple_pets(app,on);
        else if ([target isEqual:@"auto"]) {
            if (bongo_cat_platform_set_autostart(on,&error) == BONGO_CAT_OK) s->app.autostart = on;
        } else if ([target isEqual:@"theme"]) s->app.theme = value.intValue;
        else if ([target isEqual:@"language"]) {
            if (bongo_cat_i18n_reload(app->i18n,value.intValue,&error) == BONGO_CAT_OK) {
                s->app.language = value.intValue; bongo_cat_tray_sync(app->tray);
            }
        }
        if ([target isEqual:@"radius"] || [target isEqual:@"round"]) bongo_cat_macos_apply_corners(app);
        bongo_cat_app_reset_pointer_tracking(app);
        bongo_cat_window_mark_hit_dirty(app);
        bongo_cat_window_sync_click_through(app);
    } else if ([action isEqual:@"select"]) {
        bongo_cat_preferences_model_select(p,bongo_cat_models_find(&app->models,id));
    } else if ([action isEqual:@"remove"]) bongo_cat_app_remove_model(app,id,&error);
    else if ([action isEqual:@"modelName"]) {
        const BongoCatModelEntry *entry = bongo_cat_models_find(&app->models,id);
        if (!entry) return nil;
        NSString *name = [value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        bongo_cat_settings_set_model_label(s,id,[name isEqual:string(bongo_cat_model_default_name(entry))] ? "" : name.UTF8String);
    }
    else if ([action isEqual:@"folder"]) {
        const BongoCatModelEntry *e = bongo_cat_models_find(&app->models,id);
        if (e && !bongo_cat_platform_open_directory(e->storage_directory[0] ? e->storage_directory : e->directory))
            return [self text:@"pages.preference.model.hints.openDirectoryFailed" fallback:@"Unable to open model directory"];
    } else if ([action isEqual:@"shortcut"] || [action isEqual:@"behaviorKey"] || [action isEqual:@"behaviorName"]) {
        bool rename = [action isEqual:@"behaviorName"];
        char *dest = shortcut(&s->shortcuts,target);
        if (![action isEqual:@"shortcut"]) {
            BongoCatBehaviorShortcut *b = binding(s,id,true);
            if (!b) return @"No free behavior bindings";
            dest = rename ? b->label : b->shortcut;
        }
        if (!dest) return nil;
        if (rename) {
            value = [value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            for (size_t i = 0; i < app->behaviors.count; ++i) {
                BongoCatBehaviorEntry *entry = &app->behaviors.entries[i];
                if (!strcmp(entry->id,id) && [value isEqual:string(entry->label)]) { value = @""; break; }
            }
        }
        if (!rename && value.length && bongo_cat_settings_shortcut_conflicts(s,value.UTF8String,dest))
            return [self text:@"components.shortcut.hints.alreadyUsed" fallback:@"Shortcut already in use"];
        snprintf(dest,rename ? BONGO_CAT_ID_CAP : BONGO_CAT_SHORTCUT_CAP,"%s",value.UTF8String);
    } else if ([action isEqual:@"play"]) {
        for (size_t i = 0; i < app->behaviors.count; ++i)
            if (!strcmp(app->behaviors.entries[i].id,id)) bongo_cat_app_run_behavior(app,&app->behaviors.entries[i]);
    }
    app->dirty = true;
    p->render_dirty = true;
    return error.message[0] ? string(error.message) : nil;
}
@end
