/* Fixed-footprint, animated column/row partition for the logout buttons. */
typedef struct { double x, y, w, h; } TileRect;
typedef struct {
    GtkFixed parent;
    GtkWidget **tiles;
    int count, columns, rows, hovered, selected;
    TileRect *current, *start, *target;
    gint64 began;
    guint tick;
    gboolean ready;
} AnimatedGrid;
typedef struct { GtkFixedClass parent; } AnimatedGridClass;
G_DEFINE_TYPE(AnimatedGrid, animated_grid, GTK_TYPE_FIXED)

static gboolean animation_mouse_mode = TRUE;
static AnimatedGrid *menu_grid = NULL;
static const double growth_width = 0.15, growth_height = 0.25;
static const double animation_seconds = 0.26;

static void animated_targets(AnimatedGrid *g, int selected)
{
    GtkAllocation a;
    gtk_widget_get_allocation(GTK_WIDGET(g), &a);
    const double cw = (double)a.width / g->columns;
    const double rh = (double)a.height / g->rows;
    int col = selected < 0 ? -1 : selected / g->rows;
    int row = selected < 0 ? -1 : selected % g->rows;
    int neighbors = (col > 0) + (col >= 0 && col + 1 < g->columns);
    double x = 0;
    for (int c = 0; c < g->columns; ++c) {
        double width = cw;
        if (neighbors) {
            if (c == col) width += cw * growth_width;
            else if (abs(c - col) == 1) width -= cw * growth_width / neighbors;
        }
        double y = 0;
        for (int r = 0; r < g->rows; ++r) {
            int i = c * g->rows + r;
            double height = rh;
            if (c == col && g->rows > 1) {
                height += r == row ? rh * growth_height : -rh * growth_height / (g->rows - 1);
            }
            if (i < g->count) g->target[i] = (TileRect){x, y, width, height};
            y += height;
        }
        x += width;
    }
}

static void animated_allocate(AnimatedGrid *g)
{
    GtkAllocation a;
    gtk_widget_get_allocation(GTK_WIDGET(g), &a);
    for (int i = 0; i < g->count; ++i) {
        TileRect r = g->current[i];
        /* Round shared edges, rather than widths, to prevent pixel gaps. */
        int x = (int)(r.x + 0.5), y = (int)(r.y + 0.5);
        GtkAllocation child = {a.x + x, a.y + y,
            MAX(1, (int)(r.x + r.w + 0.5) - x),
            MAX(1, (int)(r.y + r.h + 0.5) - y)};
        gtk_widget_size_allocate(g->tiles[i], &child);
    }
    gtk_widget_queue_draw(GTK_WIDGET(g));
}

static gboolean animated_tick(GtkWidget *widget, GdkFrameClock *clock, gpointer data)
{
    AnimatedGrid *g = (AnimatedGrid *)widget;
    double t = (gdk_frame_clock_get_frame_time(clock) - g->began) / (animation_seconds * G_USEC_PER_SEC);
    t = CLAMP(t, 0.0, 1.0);
    /* Smooth resize without spring overshoot. */
    double eased = t * t * (3.0 - 2.0 * t);
    for (int i = 0; i < g->count; ++i) {
        TileRect s = g->start[i], d = g->target[i];
        g->current[i] = (TileRect){s.x + (d.x - s.x) * eased,
            s.y + (d.y - s.y) * eased, s.w + (d.w - s.w) * eased,
            s.h + (d.h - s.h) * eased};
    }
    animated_allocate(g);
    if (t >= 1.0) { g->tick = 0; return G_SOURCE_REMOVE; }
    return G_SOURCE_CONTINUE;
}

static void animated_refresh(AnimatedGrid *g)
{
    int selected = animation_mouse_mode ? g->hovered : -1;
    if (selected < 0) {
        for (int i = 0; i < g->count; ++i)
            if (gtk_widget_has_focus(g->tiles[i])) { selected = i; break; }
    }
    if (!g->ready || selected == g->selected) return;
    g->selected = selected;
    for (int i = 0; i < g->count; ++i) {
        GtkStyleContext *style = gtk_widget_get_style_context(g->tiles[i]);
        if (i == selected) gtk_style_context_add_class(style, "selected");
        else gtk_style_context_remove_class(style, "selected");
    }
    memcpy(g->start, g->current, sizeof(TileRect) * g->count);
    animated_targets(g, selected);
    GdkFrameClock *clock = gtk_widget_get_frame_clock(GTK_WIDGET(g));
    g->began = clock ? gdk_frame_clock_get_frame_time(clock) : g_get_monotonic_time();
    if (!g->tick) g->tick = gtk_widget_add_tick_callback(GTK_WIDGET(g), animated_tick, NULL, NULL);
    gtk_widget_queue_draw(GTK_WIDGET(g));
}

static gboolean animated_pointer(GtkWidget *widget, GdkEvent *event, gpointer data)
{
    AnimatedGrid *g = (AnimatedGrid *)gtk_widget_get_parent(widget);
    int index = GPOINTER_TO_INT(data);
    if (event->type == GDK_LEAVE_NOTIFY) {
        if (g->hovered == index) g->hovered = -1;
    } else {
        /* Resizing under a stationary pointer also causes crossing events.
         * Only actual pointer motion should take over from keyboard focus. */
        if (event->type == GDK_MOTION_NOTIFY) animation_mouse_mode = TRUE;
        g->hovered = index;
    }
    animated_refresh(g);
    return FALSE;
}

static void animated_focus(GObject *widget, GParamSpec *prop, gpointer data)
{
    animated_refresh((AnimatedGrid *)data);
}

static void animated_size(GtkWidget *widget, GtkAllocation *allocation)
{
    AnimatedGrid *g = (AnimatedGrid *)widget;
    GtkAllocation previous;
    gtk_widget_get_allocation(widget, &previous);
    GTK_WIDGET_CLASS(animated_grid_parent_class)->size_allocate(widget, allocation);
    if (!g->count || allocation->width < g->columns * 64 || allocation->height < g->rows * 64) return;
    if (!g->ready || previous.width != allocation->width || previous.height != allocation->height) {
        animated_targets(g, g->selected);
        memcpy(g->current, g->target, sizeof(TileRect) * g->count);
        memcpy(g->start, g->target, sizeof(TileRect) * g->count);
        g->ready = TRUE;
    }
    animated_allocate(g);
}

static void animated_preferred(GtkWidget *widget, gint *minimum, gint *natural)
{
    /* Children's changing geometry must never expand the outer grid. */
    *minimum = 1; *natural = 1;
}

static void animated_finalize(GObject *object)
{
    AnimatedGrid *g = (AnimatedGrid *)object;
    g_free(g->tiles); g_free(g->current); g_free(g->start); g_free(g->target);
    G_OBJECT_CLASS(animated_grid_parent_class)->finalize(object);
}

static void animated_grid_class_init(AnimatedGridClass *klass)
{
    GtkWidgetClass *w = GTK_WIDGET_CLASS(klass);
    w->size_allocate = animated_size;
    w->get_preferred_width = animated_preferred;
    w->get_preferred_height = animated_preferred;
    G_OBJECT_CLASS(klass)->finalize = animated_finalize;
}

static void animated_grid_init(AnimatedGrid *g)
{
    g->hovered = g->selected = -1;
    gtk_widget_set_hexpand(GTK_WIDGET(g), TRUE);
    gtk_widget_set_vexpand(GTK_WIDGET(g), TRUE);
}

static GtkWidget *animated_new(int count, int columns)
{
    AnimatedGrid *g = g_object_new(animated_grid_get_type(), NULL);
    g->count = count; g->columns = columns; g->rows = (count + columns - 1) / columns;
    g->tiles = g_new0(GtkWidget *, count);
    g->current = g_new0(TileRect, count);
    g->start = g_new0(TileRect, count);
    g->target = g_new0(TileRect, count);
    /* Count is filled incrementally to avoid allocating absent children. */
    g->count = 0;
    menu_grid = g;
    return GTK_WIDGET(g);
}

static void animated_add(GtkWidget *grid, GtkWidget *button, int index)
{
    AnimatedGrid *g = (AnimatedGrid *)grid;
    g->tiles[index] = button; g->count = index + 1;
    gtk_fixed_put(GTK_FIXED(grid), button, 0, 0);
    gtk_widget_add_events(button, GDK_ENTER_NOTIFY_MASK | GDK_LEAVE_NOTIFY_MASK | GDK_POINTER_MOTION_MASK);
    g_signal_connect(button, "enter-notify-event", G_CALLBACK(animated_pointer), GINT_TO_POINTER(index));
    g_signal_connect(button, "leave-notify-event", G_CALLBACK(animated_pointer), GINT_TO_POINTER(index));
    g_signal_connect(button, "motion-notify-event", G_CALLBACK(animated_pointer), GINT_TO_POINTER(index));
    g_signal_connect(button, "notify::has-focus", G_CALLBACK(animated_focus), g);
}
