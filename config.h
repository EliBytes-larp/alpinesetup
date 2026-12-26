#ifndef CONFIG_H
#define CONFIG_H

#include <X11/keysym.h>
#include <X11/XF86keysym.h>

static const int borderpx           = 1;
static const int movestep           = 35;
static const unsigned long col_norm = 0x1e2531;
static const unsigned long col_sel  = 0xd8c690;

static const int nworkspaces  = 5;
static const float mfact      = 0.55f;
static const float mfactstep  = 0.05f;
static const float cfactstep  = 0.25f;
static const float floatratio = 0.66f;

static const char termcmd[]   = "xterm";
static const char menucmd[]   = "dmenu_run -nb '#12161f' -nf '#cfd2cc' -sb '#d8c690' -sf '#12161f' -fn 'monospace:bold:size=9' -b -p 'Search:'";
static const char volupcmd[]  = "wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+";
static const char voldncmd[]  = "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-";
static const char mutecmd[]   = "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle";
static const char briupcmd[]  = "brightnessctl set +5%";
static const char bridncmd[]  = "brightnessctl set 5%-";

#define MOD Mod4Mask
#define MOUSE_MOD MOD
static const unsigned int move_button   = 1;
static const unsigned int resize_button = 3;

static const Key keys[] = {
	{ MOD,                      XK_Return,                spawncmd,        {.v = termcmd} },
	{ MOD,                      XK_s,                     spawncmd,        {.v = menucmd} },

	{ 0,                        XF86XK_AudioRaiseVolume,  spawncmd,        {.v = volupcmd} },
	{ 0,                        XF86XK_AudioLowerVolume,  spawncmd,        {.v = voldncmd} },
	{ 0,                        XF86XK_AudioMute,         spawncmd,        {.v = mutecmd} },
	{ MOD,                      XK_equal,                 spawncmd,        {.v = volupcmd} },
	{ MOD,                      XK_minus,                 spawncmd,        {.v = voldncmd} },
	{ MOD,                      XK_m,                     spawncmd,        {.v = mutecmd} },

	{ 0,                        XF86XK_MonBrightnessUp,   spawncmd,        {.v = briupcmd} },
	{ 0,                        XF86XK_MonBrightnessDown, spawncmd,        {.v = bridncmd} },
	{ MOD|ShiftMask,            XK_equal,                 spawncmd,        {.v = briupcmd} },
	{ MOD|ShiftMask,            XK_minus,                 spawncmd,        {.v = bridncmd} },

	{ MOD,                      XK_Left,                  focusdir,        {.i = 0} },
	{ MOD,                      XK_Right,                 focusdir,        {.i = 1} },
	{ MOD,                      XK_Up,                    focusdir,        {.i = 2} },
	{ MOD,                      XK_Down,                  focusdir,        {.i = 3} },

	{ MOD|ShiftMask,            XK_Left,                  movewindir,      {.i = 0} },
	{ MOD|ShiftMask,            XK_Right,                 movewindir,      {.i = 1} },
	{ MOD|ShiftMask,            XK_Up,                    movewindir,      {.i = 2} },
	{ MOD|ShiftMask,            XK_Down,                  movewindir,      {.i = 3} },

	{ MOD|ControlMask,          XK_Left,                  resizewin,       {.i = 0} },
	{ MOD|ControlMask,          XK_Right,                 resizewin,       {.i = 1} },
	{ MOD|ControlMask,          XK_Up,                    resizewin,       {.i = 2} },
	{ MOD|ControlMask,          XK_Down,                  resizewin,       {.i = 3} },

	{ MOD,                      XK_space,                 togglefloating,  {0} },
	{ MOD,                      XK_f,                     togglefullscreen,{0} },
	{ MOD|ShiftMask,            XK_q,                     killclient,      {0} },
	{ MOD|ShiftMask,            XK_e,                     quitwm,          {0} },

	{ MOD,                      XK_1,                     view,            {.i = 0} },
	{ MOD,                      XK_2,                     view,            {.i = 1} },
	{ MOD,                      XK_3,                     view,            {.i = 2} },
	{ MOD,                      XK_4,                     view,            {.i = 3} },
	{ MOD,                      XK_5,                     view,            {.i = 4} },
	{ MOD|ShiftMask,            XK_1,                     tag,             {.i = 0} },
	{ MOD|ShiftMask,            XK_2,                     tag,             {.i = 1} },
	{ MOD|ShiftMask,            XK_3,                     tag,             {.i = 2} },
	{ MOD|ShiftMask,            XK_4,                     tag,             {.i = 3} },
	{ MOD|ShiftMask,            XK_5,                     tag,             {.i = 4} },
};

#endif
