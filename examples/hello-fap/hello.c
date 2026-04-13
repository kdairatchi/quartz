// hello-fap — minimal Flipper Zero external app.
//
// Shows "Hello from quartz" centered on the canvas and exits on the back key.
// Build with the official Flipper SDK (ufbt) from this directory:
//     ufbt
// Or via quartz (Phase 2+):
//     quartz build examples/hello-fap

#include <furi.h>
#include <gui/gui.h>
#include <input/input.h>

typedef struct {
    FuriMessageQueue* input_queue;
} HelloQuartzApp;

static void hello_quartz_draw(Canvas* canvas, void* ctx) {
    UNUSED(ctx);
    canvas_clear(canvas);
    canvas_set_font(canvas, FontPrimary);
    canvas_draw_str_aligned(canvas, 64, 24, AlignCenter, AlignCenter, "Hello from quartz");
    canvas_set_font(canvas, FontSecondary);
    canvas_draw_str_aligned(canvas, 64, 44, AlignCenter, AlignCenter, "press back to exit");
}

static void hello_quartz_input(InputEvent* event, void* ctx) {
    HelloQuartzApp* app = ctx;
    furi_message_queue_put(app->input_queue, event, FuriWaitForever);
}

int32_t hello_quartz_main(void* p) {
    UNUSED(p);
    HelloQuartzApp app = {
        .input_queue = furi_message_queue_alloc(8, sizeof(InputEvent)),
    };

    ViewPort* view_port = view_port_alloc();
    view_port_draw_callback_set(view_port, hello_quartz_draw, &app);
    view_port_input_callback_set(view_port, hello_quartz_input, &app);

    Gui* gui = furi_record_open(RECORD_GUI);
    gui_add_view_port(gui, view_port, GuiLayerFullscreen);

    InputEvent event;
    for(;;) {
        if(furi_message_queue_get(app.input_queue, &event, FuriWaitForever) != FuriStatusOk)
            continue;
        if(event.type == InputTypePress && event.key == InputKeyBack) break;
    }

    view_port_enabled_set(view_port, false);
    gui_remove_view_port(gui, view_port);
    view_port_free(view_port);
    furi_record_close(RECORD_GUI);
    furi_message_queue_free(app.input_queue);
    return 0;
}
