#include <cairo-gobject.h>
#include "../src-tree/src/task-manager.c"
#include "../src-tree/src/task-manager-linux.c"

static GArray *fixture (void)
{
    /* Two browser instances, a nested different app, descendants, background,
     * missing parents, and another user's child. Order deliberately differs
     * from ancestry, as it can after PID wraparound. */
    Task tasks[] = {
        {.pid=10, .ppid=100, .uid=1000, .rss=2, .cpu_user=1},
        {.pid=11, .ppid=10, .uid=1000, .rss=3},
        {.pid=12, .ppid=10, .uid=0, .rss=999},
        {.pid=100, .ppid=1, .uid=1000, .app_pid=100, .rss=10},
        {.pid=101, .ppid=100, .uid=1000, .app_pid=101, .rss=20},
        {.pid=102, .ppid=101, .uid=1000, .rss=5},
        {.pid=200, .ppid=1, .uid=1000, .app_pid=100, .rss=7},
        {.pid=201, .ppid=200, .uid=1000, .rss=11},
        {.pid=300, .ppid=1, .uid=1000, .rss=13},
        {.pid=301, .ppid=99999, .uid=1000, .rss=17},
    };
    GArray *array = g_array_new (FALSE, FALSE, sizeof (Task));
    for (guint i = 0; i < G_N_ELEMENTS (tasks); i++)
    {
        tasks[i].pss = tasks[i].rss;
        tasks[i].pss_valid = TRUE;
    }
    g_array_append_vals (array, tasks, G_N_ELEMENTS (tasks));
    return array;
}
static void ownership_and_totals (void)
{
    GArray *array = fixture ();
    xtm_task_manager_group_applications (array);
    Task *task;
    task_list_find_for_pid (array, 100, &task, NULL);
    g_assert_cmpuint (task->group_pss, ==, 33);
    g_assert_cmpfloat (task->group_cpu_user, ==, 1);
    task_list_find_for_pid (array, 101, &task, NULL);
    g_assert_cmpuint (task->group_pss, ==, 25);
    task_list_find_for_pid (array, 11, &task, NULL);
    g_assert_cmpint (task->app_pid, ==, 100);
    g_assert_cmpint (task->ppid, ==, 10);
    g_assert_cmpuint (task->group_pss, ==, 3);
    task_list_find_for_pid (array, 102, &task, NULL);
    g_assert_cmpint (task->app_pid, ==, 101);
    for (guint i = 0; i < array->len; i++)
    {
        task = &g_array_index (array, Task, i);
        if (task->pid == 12 || task->pid >= 300) g_assert_cmpint (task->app_pid, ==, 0);
    }
    g_array_free (array, TRUE);
}
static void departed_owner_and_cycles (void)
{
    Task tasks[] = {
        {.pid=10, .ppid=11, .uid=1000, .rss=2},
        {.pid=11, .ppid=10, .uid=1000, .rss=3},
        {.pid=20, .ppid=100, .uid=1000, .rss=5},
    };
    GArray *array = g_array_new (FALSE, FALSE, sizeof (Task));
    g_array_append_vals (array, tasks, G_N_ELEMENTS (tasks));
    xtm_task_manager_group_applications (array);
    for (guint i = 0; i < array->len; i++) g_assert_cmpint (g_array_index (array, Task, i).app_pid, ==, 0);
    g_array_free (array, TRUE);
}
static void details_use_real_parent_and_memory (void)
{
    GArray *array = fixture ();
    xtm_task_manager_aggregate_children (array);
    Task *task;
    task_list_find_for_pid (array, 100, &task, NULL);
    g_assert_cmpuint (task->rss, ==, 10);
    g_assert_cmpint (task->ppid, ==, 1);
    g_assert_cmpuint (task->group_pss, ==, 1039);
    g_array_free (array, TRUE);
}
static void model_projection_and_numeric_sort (void)
{
    GType types[XTM_PTV_N_COLUMNS] = {
        CAIRO_GOBJECT_TYPE_SURFACE, G_TYPE_STRING, G_TYPE_STRING, G_TYPE_UINT,
        G_TYPE_UINT, G_TYPE_STRING, G_TYPE_UINT64, G_TYPE_STRING,
        G_TYPE_UINT64, G_TYPE_STRING, G_TYPE_UINT64, G_TYPE_STRING,
        G_TYPE_UINT64, G_TYPE_STRING, G_TYPE_UINT, G_TYPE_STRING,
        G_TYPE_FLOAT, G_TYPE_STRING, G_TYPE_FLOAT, G_TYPE_STRING,
        G_TYPE_INT, G_TYPE_STRING, G_TYPE_STRING, G_TYPE_LONG, G_TYPE_UINT
    };
    GtkListStore *model = gtk_list_store_newv (XTM_PTV_N_COLUMNS, types);
    XtmTaskManager manager = { .model = GTK_TREE_MODEL (model) };
    GArray *array = fixture ();
    for (guint i = 0; i < array->len; i++)
        g_array_index (array, Task, i).pss = g_array_index (array, Task, i).rss / 2;
    xtm_task_manager_group_applications (array);
    applications_view = TRUE;
    full_cmdline = FALSE;
    for (guint i = 0; i < array->len; i++)
        model_add_task (&manager, &g_array_index (array, Task, i), 0);
    gtk_tree_sortable_set_sort_column_id (GTK_TREE_SORTABLE (model), XTM_PTV_COLUMN_GROUP_MEMORY, GTK_SORT_DESCENDING);
    GtkTreeIter iter;
    guint64 previous = G_MAXUINT64;
    gboolean valid = gtk_tree_model_get_iter_first (GTK_TREE_MODEL (model), &iter);
    while (valid)
    {
        guint pid, ppid, owner;
        guint64 memory;
        gtk_tree_model_get (GTK_TREE_MODEL (model), &iter, XTM_PTV_COLUMN_PID, &pid,
            XTM_PTV_COLUMN_PPID, &ppid, XTM_PTV_COLUMN_APP_PID, &owner,
            XTM_PTV_COLUMN_GROUP_MEMORY, &memory, -1);
        g_assert_cmpuint (memory, <=, previous);
        previous = memory;
        g_assert_cmpuint (ppid, ==, owner == pid ? 0 : owner);
        if (pid == 100) g_assert_cmpuint (memory, ==, 15);
        if (pid == 11) g_assert_cmpuint (ppid, ==, 100);
        valid = gtk_tree_model_iter_next (GTK_TREE_MODEL (model), &iter);
    }
    applications_view = FALSE;
    valid = gtk_tree_model_get_iter_first (GTK_TREE_MODEL (model), &iter);
    while (valid)
    {
        guint pid;
        Task *task;
        gtk_tree_model_get (GTK_TREE_MODEL (model), &iter, XTM_PTV_COLUMN_PID, &pid, -1);
        task_list_find_for_pid (array, pid, &task, NULL);
        model_update_tree_iter (&manager, &iter, 0, TRUE, task);
        guint ppid;
        guint64 rss;
        gtk_tree_model_get (GTK_TREE_MODEL (model), &iter, XTM_PTV_COLUMN_PPID, &ppid,
            XTM_PTV_COLUMN_MEMORY, &rss, -1);
        g_assert_cmpuint (ppid, ==, task->ppid);
        g_assert_cmpuint (rss, ==, task->pss);
        valid = gtk_tree_model_iter_next (GTK_TREE_MODEL (model), &iter);
    }
    g_array_free (array, TRUE);
    g_object_unref (model);
}
static void shared_pages_and_partial_totals (void)
{
    /* Each process has 4 KiB private + the same 4 KiB shared page. RSS is
     * 8 KiB each; PSS is 4 + 4/2 = 6 KiB each. Physical total is 12 KiB. */
    Task tasks[] = {
        {.pid=100, .uid=1000, .app_pid=100, .rss=8192, .pss=6144, .pss_valid=TRUE},
        {.pid=101, .uid=1000, .ppid=100, .rss=8192, .pss=6144, .pss_valid=TRUE},
    };
    GArray *array = g_array_new (FALSE, FALSE, sizeof (Task));
    g_array_append_vals (array, tasks, G_N_ELEMENTS (tasks));
    xtm_task_manager_group_applications (array);
    Task *owner = &g_array_index (array, Task, 0);
    g_assert_cmpuint (tasks[0].rss + tasks[1].rss, ==, 16384);
    g_assert_cmpuint (owner->group_pss, ==, 12288);
    g_assert_true (owner->group_pss_valid);
    g_array_index (array, Task, 1).pss = 0;
    g_array_index (array, Task, 1).pss_valid = FALSE;
    xtm_task_manager_group_applications (array);
    g_assert_cmpuint (owner->group_pss, ==, 6144);
    g_assert_false (owner->group_pss_valid);
    gchar *partial = format_proportional_memory (owner->group_pss, owner->group_pss_valid);
    g_assert_true (g_str_has_prefix (partial, "≥ "));
    g_free (partial);
    partial = format_proportional_memory (0, FALSE);
    g_assert_cmpstr (partial, ==, "—");
    g_free (partial);
    g_array_free (array, TRUE);
}

static void proportional_memory_parser (void)
{
    static const gchar *cases[] = {
        "Rss: 1234 kB\nPss_Dirty: 999 kB\nPss: 42 kB\n",
        "Pss: 0 kB\n", "Pss_Anon: 42 kB\n", "Pss: -42 kB\n",
        "Pss: 18446744073709551615 kB\n", "Pss: 42 MB\n",
        "Pss: 42 kB invalid\n"
    };
    for (guint i = 0; i < G_N_ELEMENTS (cases); i++)
    {
        FILE *file = tmpfile ();
        g_assert_nonnull (file);
        fputs (cases[i], file);
        rewind (file);
        guint64 bytes = 123;
        gboolean valid = read_proportional_memory (file, &bytes);
        g_assert_cmpint (valid, ==, i < 2);
        if (i < 2) g_assert_cmpuint (bytes, ==, i == 0 ? 42 * 1024 : 0);
        else g_assert_cmpuint (bytes, ==, 123);
        fclose (file);
    }
}

static void proportional_memory_maps_parser (void)
{
    const gchar *cases[] = {
        "00400000-00500000 r-xp\nRss: 50 kB\nPss: 10 kB\nPss_Dirty: 9 kB\nPss: 20 kB\n",
        "Pss: 0 kB\nPss: 0 kB\n",
        "Rss: 50 kB\n",
        "Pss: 10 kB\nPss: invalid",
        "Pss: 9007199254740992 kB\nPss: 9007199254740992 kB\n"
    };
    for (guint i = 0; i < G_N_ELEMENTS (cases); i++)
    {
        FILE *file = tmpfile ();
        fputs (cases[i], file);
        rewind (file);
        guint64 bytes = 123;
        gboolean valid = read_memory_maps (file, &bytes);
        g_assert_cmpint (valid, ==, i < 2);
        if (i < 2) g_assert_cmpuint (bytes, ==, i == 0 ? 30 * 1024 : 0);
        else g_assert_cmpuint (bytes, ==, 123);
        fclose (file);
    }
}

static void proportional_memory_cache_and_failures (void)
{
    Task cached = {.pid=getpid(), .uid=getuid(), .rss=1, .pss=777, .pss_valid=TRUE};
    GArray *previous = g_array_new (FALSE, FALSE, sizeof (Task));
    g_array_append_val (previous, cached);
    GArray *current = g_array_new (FALSE, FALSE, sizeof (Task));
    Task task = cached;
    task.pss = 0;
    task.pss_valid = FALSE;
    g_array_append_val (current, task);
    XtmTaskManager manager = {.tasks=previous, .pss_sampled_at=g_get_monotonic_time()};
    xtm_task_manager_sample_proportional_memory (&manager, current);
    g_assert_cmpuint (g_array_index (current, Task, 0).pss, ==, 777);
    manager.pss_sampled_at = 0;
    xtm_task_manager_sample_proportional_memory (&manager, current);
    g_assert_true (g_array_index (current, Task, 0).pss_valid);
    g_assert_cmpuint (g_array_index (current, Task, 0).pss, >, 777);
    task.pid = G_MAXINT;
    task.rss = 4096;
    task.pss = 0;
    task.pss_valid = FALSE;
    g_array_append_val (current, task);
    xtm_task_manager_sample_proportional_memory (&manager, current);
    g_assert_false (g_array_index (current, Task, 1).pss_valid);
    g_assert_cmpuint (g_array_index (current, Task, 1).pss, ==, 0);
    task.rss = 0;
    g_array_index (current, Task, 1) = task;
    xtm_task_manager_sample_proportional_memory (&manager, current);
    g_assert_true (g_array_index (current, Task, 1).pss_valid);
    g_assert_cmpuint (g_array_index (current, Task, 1).pss, ==, 0);
    g_array_free (current, TRUE);
    g_array_free (previous, TRUE);
}

int main (int argc, char **argv)
{
    g_test_init (&argc, &argv, NULL);
    g_test_add_func ("/applications/ownership-and-totals", ownership_and_totals);
    g_test_add_func ("/applications/departed-owner-and-cycles", departed_owner_and_cycles);
    g_test_add_func ("/details/real-parent-and-memory", details_use_real_parent_and_memory);
    g_test_add_func ("/model/projection-and-numeric-sort", model_projection_and_numeric_sort);
    g_test_add_func ("/memory/shared-pages-and-partial-totals", shared_pages_and_partial_totals);
    g_test_add_func ("/memory/parser", proportional_memory_parser);
    g_test_add_func ("/memory/maps-parser", proportional_memory_maps_parser);
    g_test_add_func ("/memory/cache-and-failures", proportional_memory_cache_and_failures);
    return g_test_run ();
}
