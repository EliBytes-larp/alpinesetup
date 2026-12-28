#ifndef CONFIG_H
#define CONFIG_H

#include <X11/XF86keysym.h>
#include <X11/keysym.h>

// Layout
static const unsigned int borderpx = 1;
static const unsigned int gappih   = 4;
static const unsigned int gappoh   = 6;
static const float        mfact    = 0.55f;

// Colors
static const char col_norm[]   = "#45475a";
static const char col_sel[]    = "#f5c2e7";
static const char col_bg[]     = "#1e1e2e";
static const char col_fg[]     = "#cdd6f4";
static const char col_selfg[]  = "#313244";
static const char col_status[] = "#f2cdcd";
static const char col_occ[]    = "#cba6f7";

// Bar
static const char font[]            = "monospace:size=10";
static const int  bar               = 1;
static const int  bartop            = 1;
static const unsigned int barpad    = 2;
static const unsigned int barborder = 1;

// Icons & behavior
static const char icon_tile[]   = "[#]";
static const char icon_float[]  = "[~]";
static const char icon_mono[]   = "[M]";
static const char *tagicons[]   = { "⬤", "⬤", "⬤", "⬤", "⬤", "⬤", "⬤", "⬤", "⬤" };
static const int hoverfocus     = 1;

// Apps
static const char *termcmd[]    = { "xterm", NULL };
static const char *browsercmd[] = { "librewolf", NULL };
static const char *menucmd[]    = {
	"dmenu_run",
	"-p",  "Search:",
	"-fn", "monospace:size=10:bold",
	"-nb", "#1e1e2e",
	"-nf", "#cdd6f4",
	"-sb", "#f5c2e7",
	"-sf", "#11111b",
	NULL
};

// Media & brightness
static const char *volup[]   = { "pactl", "set-sink-volume", "@DEFAULT_SINK@", "+5%", NULL };
static const char *voldown[] = { "pactl", "set-sink-volume", "@DEFAULT_SINK@", "-5%", NULL };
static const char *volmute[] = { "pactl", "set-sink-mute", "@DEFAULT_SINK@", "toggle", NULL };
static const char *brup[]    = { "sh", "-c", "brightnessctl set +5%", NULL };
static const char *brdown[]  = { "sh", "-c", "brightnessctl set 5%-", NULL };

// Keybinds
#define MOD Mod4Mask
static const Key keys[] = {
	// Launch
	{ MOD,              XK_Return, spawncmd,         { .v = termcmd } },
	{ MOD,              XK_s,      spawncmd,         { .v = menucmd } },
	{ MOD | ShiftMask,  XK_b,      spawncmd,         { .v = browsercmd } },

	// Window management
	{ MOD | ShiftMask,  XK_q,      killclient,       { 0 } },
	{ MOD | ShiftMask,  XK_e,      quitwm,           { 0 } },
	{ MOD,              XK_r,      reloadwm,         { 0 } },

	// Focus
	{ MOD,              XK_Left,   focusdir,         { .i = 0 } },
	{ MOD,              XK_Right,  focusdir,         { .i = 1 } },
	{ MOD,              XK_Up,     focusdir,         { .i = 2 } },
	{ MOD,              XK_Down,   focusdir,         { .i = 3 } },
	{ MOD,              XK_Tab,    focusnext,        { .i = 1 } },
	{ MOD | ShiftMask,  XK_Tab,    focusnext,        { .i = -1 } },

	// Move
	{ MOD | ShiftMask,  XK_Left,   movewindir,       { .i = 0 } },
	{ MOD | ShiftMask,  XK_Right,  movewindir,       { .i = 1 } },
	{ MOD | ShiftMask,  XK_Up,     movewindir,       { .i = 2 } },
	{ MOD | ShiftMask,  XK_Down,   movewindir,       { .i = 3 } },

	// Resize
	{ MOD | ControlMask, XK_Left,  resizewin,        { .i = 0 } },
	{ MOD | ControlMask, XK_Right, resizewin,        { .i = 1 } },
	{ MOD | ControlMask, XK_Up,    resizewin,        { .i = 2 } },
	{ MOD | ControlMask, XK_Down,  resizewin,        { .i = 3 } },

	// Toggles
	{ MOD,              XK_f,      togglefullscreen, { 0 } },
	{ MOD,              XK_b,      togglebar,        { 0 } },
	{ MOD,              XK_space,  togglefloating,   { 0 } },
	{ MOD,              XK_m,      togglelayout,     { 0 } },

	// Monitors
	{ MOD | Mod1Mask,             XK_Left,  focusmon, { .i = -1 } },
	{ MOD | Mod1Mask,             XK_Right, focusmon, { .i = 1 } },
	{ MOD | Mod1Mask | ShiftMask, XK_Left,  tagmon,   { .i = -1 } },
	{ MOD | Mod1Mask | ShiftMask, XK_Right, tagmon,   { .i = 1 } },

	// Media keys
	{ 0, XF86XK_AudioRaiseVolume,  spawncmd, { .v = volup } },
	{ 0, XF86XK_AudioLowerVolume,  spawncmd, { .v = voldown } },
	{ 0, XF86XK_AudioMute,         spawncmd, { .v = volmute } },
	{ 0, XF86XK_MonBrightnessUp,   spawncmd, { .v = brup } },
	{ 0, XF86XK_MonBrightnessDown, spawncmd, { .v = brdown } },

	// Workspaces
	{ MOD, XK_1, view, { .i = 0 } }, { MOD, XK_2, view, { .i = 1 } },
	{ MOD, XK_3, view, { .i = 2 } }, { MOD, XK_4, view, { .i = 3 } },
	{ MOD, XK_5, view, { .i = 4 } }, { MOD, XK_6, view, { .i = 5 } },
	{ MOD, XK_7, view, { .i = 6 } }, { MOD, XK_8, view, { .i = 7 } },
	{ MOD, XK_9, view, { .i = 8 } },

	// Move window to workspace
	{ MOD | ShiftMask, XK_1, tag, { .i = 0 } }, { MOD | ShiftMask, XK_2, tag, { .i = 1 } },
	{ MOD | ShiftMask, XK_3, tag, { .i = 2 } }, { MOD | ShiftMask, XK_4, tag, { .i = 3 } },
	{ MOD | ShiftMask, XK_5, tag, { .i = 4 } }, { MOD | ShiftMask, XK_6, tag, { .i = 5 } },
	{ MOD | ShiftMask, XK_7, tag, { .i = 6 } }, { MOD | ShiftMask, XK_8, tag, { .i = 7 } },
	{ MOD | ShiftMask, XK_9, tag, { .i = 8 } },
};

#endif
