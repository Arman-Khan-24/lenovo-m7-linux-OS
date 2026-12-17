/*
 * Copyright (c) 2010 Mike Massonnet, <mmassonnet@xfce.org>
 * Copyright (c) 2018 Rozhuk Ivan <rozhuk.im@gmail.com>
 *
 * This program is free software; you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation; either version 2 of the License, or (at
 * your option) any later version.
 */

#ifdef HAVE_CONFIG_H
#include "config.h"
#endif

#include "app-manager.h"
#include "task-manager.h"
#include <gtk/gtk.h>
#include <gio/gdesktopappinfo.h>



typedef struct _XtmAppManagerClass XtmAppManagerClass;
struct _XtmAppManagerClass
{
	GObjectClass parent_class;
};
struct _XtmAppManager
{
	GObject parent;
	/*<private>*/
	GArray *apps;
	GList *desktop_apps;
};
G_DEFINE_TYPE (XtmAppManager, xtm_app_manager, G_TYPE_OBJECT)

static void xtm_app_manager_finalize (GObject *object);

static GPid app_get_pid (WnckApplication *application);
static gint app_pid_compare_fn (gconstpointer a, gconstpointer b);
static void apps_add_application (XtmAppManager *manager, WnckApplication *application, GPid pid);
static void apps_remove_application (GArray *apps, WnckApplication *application);
static App *apps_lookup_pid (GArray *apps, GPid pid);
static App *apps_lookup_app (GArray *apps, WnckApplication *application);
static void application_opened (WnckScreen *screen, WnckApplication *application, XtmAppManager *manager);
static void application_closed (WnckScreen *screen, WnckApplication *application, XtmAppManager *manager);
static void scale_factor_changed (GdkMonitor *monitor);
static void
xtm_app_manager_class_init (XtmAppManagerClass *klass)
{
	GObjectClass *class = G_OBJECT_CLASS (klass);
	xtm_app_manager_parent_class = g_type_class_peek_parent (klass);
	class->finalize = xtm_app_manager_finalize;
}

static void
xtm_app_manager_init (XtmAppManager *manager)
{
	WnckApplication *application;
	WnckScreen *screen = wnck_screen_get_default ();
	GdkMonitor *monitor = gdk_display_get_monitor (gdk_display_get_default (), 0);
	GList *windows, *l;
	/* Retrieve initial applications */
	while (gtk_events_pending ())
		gtk_main_iteration ();

	/* Adapt wnck default icon size when UI scale changes (this is X11 only so
	 * the scale factor is the same for all monitors) */
	if (monitor != NULL)
	{
		scale_factor_changed (monitor);
		g_signal_connect (monitor, "notify::scale-factor", G_CALLBACK (scale_factor_changed), NULL);
	}
	wnck_screen_force_update (screen);
	manager->desktop_apps = g_app_info_get_all ();
	manager->apps = g_array_new (FALSE, FALSE, sizeof (App));
	windows = wnck_screen_get_windows (screen);
	for (l = windows; l != NULL; l = l->next)
	{
		WnckWindow *window = WNCK_WINDOW (l->data);
		if (wnck_window_get_window_type (window) != WNCK_WINDOW_NORMAL)
			continue;

		application = wnck_window_get_application (window);
		apps_add_application (manager, application, app_get_pid (application));
	}

	G_DEBUG_FMT ("Initial applications: %d", manager->apps->len);
	/* Connect signals */
	g_signal_connect (screen, "application-opened", G_CALLBACK (application_opened), manager);
	g_signal_connect (screen, "application-closed", G_CALLBACK (application_closed), manager);
}

static void
xtm_app_manager_finalize (GObject *object)
{
    XtmAppManager *manager = XTM_APP_MANAGER (object);
    for (guint i = 0; i < manager->apps->len; i++)
        cairo_surface_destroy (g_array_index (manager->apps, App, i).surface);
    g_signal_handlers_disconnect_by_data (wnck_screen_get_default (), manager);
    g_list_free_full (manager->desktop_apps, g_object_unref);
	g_array_free (manager->apps, TRUE);

	G_OBJECT_CLASS (xtm_app_manager_parent_class)->finalize (object);
}

static GPid
app_get_pid (WnckApplication *application)
{
	GPid pid;
	GList *windows;
	if (NULL == application)
		return (0);
	pid = wnck_application_get_pid (application);
	if (pid != 0)
		return (pid);
	windows = wnck_application_get_windows (application);
	if (NULL != windows && NULL != windows->data)
		return (wnck_window_get_pid (WNCK_WINDOW (windows->data)));
	return (0);
}

static gint
app_pid_compare_fn (gconstpointer a, gconstpointer b)
{
	return ((const App *)a)->pid - ((const App *)b)->pid;
}
static void
apps_add_application (XtmAppManager *manager, WnckApplication *application, GPid pid)
{
	GArray *apps = manager->apps;
	App app = { 0 };
	GdkMonitor *monitor;
	GdkPixbuf *pixbuf;
	gint scale_factor = 1;

	if (pid <= 0 || application == NULL || apps_lookup_pid (apps, pid))
		return;

	app.application = application;
	app.pid = pid;
	g_snprintf (app.name, sizeof (app.name), "%s", wnck_application_get_name (application));
    GList *windows = wnck_application_get_windows (application);
    const gchar *wmclass = windows ? wnck_window_get_class_group_name (windows->data) : NULL;
    gchar procpath[64];
    g_snprintf (procpath, sizeof procpath, "/proc/%d/exe", pid);
    gchar *exe = g_file_read_link (procpath, NULL);
    gchar *base = exe ? g_path_get_basename (exe) : NULL;
    g_snprintf (app.identity, sizeof app.identity, "%s", wmclass ? wmclass : (exe ? exe : app.name));
    GAppInfo *match = NULL;
    for (GList *l = manager->desktop_apps; l; l = l->next)
    {
        GAppInfo *info = l->data;
        if (!G_IS_DESKTOP_APP_INFO (info)) continue;
        const gchar *cls = g_desktop_app_info_get_startup_wm_class (G_DESKTOP_APP_INFO (info));
        if (cls && wmclass && g_ascii_strcasecmp (cls, wmclass) == 0)
        { match = info; break; }
        const gchar *binary = g_app_info_get_executable (info);
        gchar *binary_base = binary ? g_path_get_basename (binary) : NULL;
        if (!match && base && g_strcmp0 (base, binary_base) == 0 &&
            g_strcmp0 (base, "electron") != 0 && g_strcmp0 (base, "python") != 0 &&
            g_strcmp0 (base, "python3") != 0 && g_strcmp0 (base, "java") != 0 &&
            g_strcmp0 (base, "wine") != 0 && g_strcmp0 (base, "env") != 0)
            match = info;
        g_free (binary_base);
    }
    if (match)
    {
        g_snprintf (app.name, sizeof app.name, "%s", g_app_info_get_display_name (match));
        g_snprintf (app.identity, sizeof app.identity, "%s", g_app_info_get_id (match));
    }
    else if (wmclass && *wmclass)
    {
        g_snprintf (app.name, sizeof app.name, "%s", wmclass);
        app.name[0] = g_ascii_toupper (app.name[0]);
    }
    g_free (base);
    g_free (exe);
	monitor = gdk_display_get_monitor (gdk_display_get_default (), 0);
	if (monitor != NULL)
		scale_factor = gdk_monitor_get_scale_factor (monitor);
	pixbuf = wnck_application_get_mini_icon (application);
	app.surface = gdk_cairo_surface_create_from_pixbuf (pixbuf, scale_factor, NULL);

	g_array_append_val (apps, app);
	g_array_sort (apps, app_pid_compare_fn);
}

static void
apps_remove_application (GArray *apps, WnckApplication *application)
{
	App *app = apps_lookup_pid (apps, app_get_pid (application));
	if (app == NULL)
		app = apps_lookup_app (apps, application);
	if (app == NULL)
		return;
	cairo_surface_destroy (app->surface);
	g_array_remove_index (apps, (guint)(((size_t)app - (size_t)apps->data) / sizeof (App)));
}

static App *
apps_lookup_pid (GArray *apps, GPid pid)
{
	App tapp;

	if (apps->data == NULL)
		return (NULL);

	tapp.pid = pid;

	return bsearch (&tapp, apps->data, apps->len, sizeof (App), app_pid_compare_fn);
}
static App *
apps_lookup_app (GArray *apps, WnckApplication *application)
{
	App *tapp;
	guint i;

	for (i = 0; i < apps->len; i++)
	{
		tapp = &g_array_index (apps, App, i);
		if (tapp->application == application)
			return (tapp);
	}

	return (NULL);
}
static void
application_opened (WnckScreen *screen __unused, WnckApplication *application, XtmAppManager *manager)
{
	GPid pid = app_get_pid (application);
	G_DEBUG_FMT ("Application opened %p %d", (void *)application, pid);
	apps_add_application (manager, application, pid);
}
static void
application_closed (WnckScreen *screen __unused, WnckApplication *application, XtmAppManager *manager)
{
	G_DEBUG_FMT ("Application closed %p", (void *)application);
	apps_remove_application (manager->apps, application);
}

static void
scale_factor_changed (GdkMonitor *monitor)
{
	wnck_set_default_mini_icon_size (WNCK_DEFAULT_MINI_ICON_SIZE * gdk_monitor_get_scale_factor (monitor));
}



XtmAppManager *
xtm_app_manager_new (void)
{
	return g_object_new (XTM_TYPE_APP_MANAGER, NULL);
}
App *
xtm_app_manager_get_app_from_pid (XtmAppManager *manager, GPid pid)
{
	return apps_lookup_pid (manager->apps, pid);
}

