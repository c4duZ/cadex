/* Cadex core C API. The only door from the apps into the core (ADR 0002).
 *
 * Conventions:
 * - Functions are prefixed cadex_<feature>_.
 * - Every call that can fail returns a cadex_status; CADEX_OK is success.
 * - Whoever allocates frees: buffers returned by the core are released with
 *   cadex_free.
 */
#ifndef CADEX_H
#define CADEX_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* ---- Status (core/status.zig) ------------------------------------------ */

typedef int32_t cadex_status;

#define CADEX_OK 0
#define CADEX_INVALID_ARGUMENT 1
#define CADEX_OUT_OF_MEMORY 2
#define CADEX_SPAWN_FAILED 3
#define CADEX_IO_FAILED 4
#define CADEX_NOT_FOUND 5      /* the path does not exist */
#define CADEX_NOT_AUTHORIZED 6 /* outside every authorized directory */
#define CADEX_PERMISSION_DENIED 7
#define CADEX_ALREADY_EXISTS 8 /* the name is taken */
#define CADEX_TOO_LARGE 9      /* above the size limit asked for */
#define CADEX_BINARY 10        /* not a text file */
#define CADEX_GIT_MISSING 11   /* no working git on the PATH */

/* Releases a buffer returned by the core. NULL is accepted. */
void cadex_free(void *ptr);

/* The language of the few texts the core writes for people (git messages,
 * the name of a pasted copy): "pt" for Portuguese, anything else English.
 * Call once at launch, before any other call (docs/adr/0015). */
void cadex_set_language(const char *code);

/* ---- Terminal (core/features/terminal) --------------------------------- */

typedef struct cadex_terminal cadex_terminal;

typedef struct {
    uint16_t cols;
    uint16_t rows;
    /* Directory the shell starts in. NULL: the inherited directory. */
    const char *cwd;
    /* Shell to run. NULL or "": $SHELL, then /bin/zsh. */
    const char *shell;
    /* Passed back to the callbacks. */
    void *context;
    /* Called on the core's reader thread: new output, schedule a redraw.
     * Must return quickly and must not call cadex_terminal_close. */
    void (*on_output)(void *context);
    /* Called on the reader thread when the shell exits on its own, with the
     * exit code (128 + signal if killed). Must not call cadex_terminal_close. */
    void (*on_exit)(void *context, int32_t exit_code);
    /* Called on the reader thread when the title changes (OSC 0/2); read it
     * with cadex_terminal_copy_title. Same rules as on_output. */
    void (*on_title)(void *context);
    /* Called on the reader thread when the program rings the bell. */
    void (*on_bell)(void *context);
    /* Lines of history to keep (at most 100 000). 0: 10 000. */
    uint32_t history_lines;
    /* Called on the reader thread when a local server's address shows up in
     * the output (http://localhost:5173/), once per address per session;
     * url is valid during the call. NULL: no detection. */
    void (*on_local_url)(void *context, const char *url);
    /* Called on the reader thread when an agent reports its state by the
     * program status protocol (OSC 7501); read it with
     * cadex_terminal_agent_status. NULL: no notice (the query is still
     * answered and the state kept). */
    void (*on_agent_status)(void *context);
    /* Called on the reader thread when the program asks for a desktop
     * notification (OSC 777 notify, OSC 9); title and body are UTF-8, cut
     * to 256 and 1024 bytes, valid during the call. NULL: dropped. */
    void (*on_notification)(void *context, const char *title, const char *body);
    /* terminal.keepSessions (macOS): the session lives in the terminal daemon
     * on daemon_socket, named daemon_session; daemon_attach takes an existing
     * one back (CADEX_NOT_FOUND when the daemon has none by that name).
     * NULL socket: a pty of the session's own, as before. */
    const char *daemon_socket;
    const char *daemon_session;
    bool daemon_attach;
    /* Output saved before the Mac restarted, shown before the shell's own;
     * the file is deleted once read. NULL: none. */
    const char *replay_path;
} cadex_terminal_options;

/* What an agent in the terminal last said it is doing (OSC 7501, the root
 * record only). Claude Code sends state, kind and a line of text. */
enum {
    CADEX_AGENT_NONE = 0,
    CADEX_AGENT_IDLE = 1,
    CADEX_AGENT_WORKING = 2,
    CADEX_AGENT_DONE = 3,
    CADEX_AGENT_BLOCKED = 4,
    CADEX_AGENT_FAILED = 5,
};
enum {
    CADEX_AGENT_KIND_NONE = 0,
    CADEX_AGENT_KIND_PERMISSION = 1,
    CADEX_AGENT_KIND_QUESTION = 2,
    CADEX_AGENT_KIND_AUTH = 3,
};
typedef struct {
    uint8_t state; /* CADEX_AGENT_* */
    uint8_t kind;  /* CADEX_AGENT_KIND_*, when blocked */
    uint8_t app_len;
    char app[32];  /* "claude-code", not NUL-terminated */
    uint16_t msg_len;
    char msg[2048]; /* the decoded text, UTF-8, not NUL-terminated */
} cadex_agent_status;

cadex_status cadex_terminal_agent_status(cadex_terminal *session, cadex_agent_status *out);

/* The command the shell runs or ran last, from its OSC 133 marks (Cadex's zsh integration):
 * running, the text (UTF-8, not NUL-terminated), and the last one's text and exit code. seq
 * changes at each start and end. Its changes come through on_title. */
typedef struct {
    uint8_t running;
    uint8_t has_exit;
    int32_t exit_code;
    uint32_t seq;
    uint16_t text_len;
    uint8_t text[512];
    uint16_t last_len;
    uint8_t last[512];
} cadex_shell_command;

cadex_status cadex_terminal_shell_command(cadex_terminal *session, cadex_shell_command *out);

/* Starts a login shell on a new pty. */
cadex_status cadex_terminal_open(const cadex_terminal_options *options, cadex_terminal **out);

/* Ends the shell (SIGHUP, then SIGKILL after 200 ms) and frees the session.
 * No callback runs after this returns. NULL is accepted. */
void cadex_terminal_close(cadex_terminal *terminal);

/* Sends input to the shell: typed keys, pasted text. */
cadex_status cadex_terminal_write(cadex_terminal *terminal, const uint8_t *bytes, size_t len);

/* -- Keys (core/features/terminal/input.zig) -- */

/* Keys that are not text. CADEX_KEY_NONE: the event is text with Ctrl or
 * Alt (Ctrl+C, Meta+B). */
#define CADEX_KEY_NONE        0
#define CADEX_KEY_ENTER       1
#define CADEX_KEY_TAB         2
#define CADEX_KEY_BACKSPACE   3
#define CADEX_KEY_ESCAPE      4
#define CADEX_KEY_DELETE      5
#define CADEX_KEY_INSERT      6
#define CADEX_KEY_HOME        7
#define CADEX_KEY_END         8
#define CADEX_KEY_PAGE_UP     9
#define CADEX_KEY_PAGE_DOWN   10
#define CADEX_KEY_UP          11
#define CADEX_KEY_DOWN        12
#define CADEX_KEY_LEFT        13
#define CADEX_KEY_RIGHT       14
/* F1..F12 are CADEX_KEY_F1 + 0..11. */
#define CADEX_KEY_F1          15
#define CADEX_KEY_F12         26

#define CADEX_MOD_SHIFT (1u << 0)
#define CADEX_MOD_CTRL  (1u << 1)
/* Only when Option acts as Meta; otherwise Option composes text. */
#define CADEX_MOD_ALT   (1u << 2)
#define CADEX_MOD_SUPER (1u << 3)

/* Sends a key press, encoded for the program's current modes (application
 * cursor keys, modifiers, kitty keyboard protocol). text: what the key typed
 * with Shift but without Ctrl or Option ("A" for Ctrl+Shift+A), may be empty.
 * unshifted_codepoint: the key without Shift ('a'), or 0. */
cadex_status cadex_terminal_key(cadex_terminal *terminal, uint16_t key, uint8_t mods,
                                const uint8_t *text, size_t text_len,
                                uint32_t unshifted_codepoint);

/* New size in cells, plus the cell size in pixels (programs may ask for it). */
cadex_status cadex_terminal_resize(cadex_terminal *terminal, uint16_t cols, uint16_t rows,
                                   uint16_t cell_width_px, uint16_t cell_height_px);

/* True while a program other than the shell runs in the foreground. */
bool cadex_terminal_has_foreground_process(cadex_terminal *terminal);

/* The foreground program's process group, 0 when the shell owns the terminal
 * (or on Windows). The app matches an agent's pid to its terminal with it. */
int32_t cadex_terminal_foreground_group(cadex_terminal *terminal);

/* The shell's pid, 0 once it ended (or on Windows). The app knows a
 * `cadex claude` typed in one of its terminals by it (plan 22, phase C). */
int32_t cadex_terminal_shell_pid(cadex_terminal *terminal);

/* How many other screens share the terminal's session in the daemon (plan 39
 * A: the phone by `cadex attach`), for the tab's mark; 0 when none. Mac only. */
uint32_t cadex_terminal_guests(cadex_terminal *terminal);

/* The title the program set (OSC 0/2), not NUL-terminated. Free with
 * cadex_free. No title: *out is NULL and *out_len is 0. */
cadex_status cadex_terminal_copy_title(cadex_terminal *terminal, uint8_t **out, size_t *out_len);

/* The session's current directory: what the shell reported with OSC 7
 * (file://host/path decoded), or else the directory of the program in the
 * foreground. Not NUL-terminated; free with cadex_free. Unknown: *out NULL. */
cadex_status cadex_terminal_copy_working_directory(cadex_terminal *terminal, uint8_t **out, size_t *out_len);

/* The cursor's default shape (CADEX_CURSOR_BLOCK, _BAR, _UNDERLINE) and
 * blinking, from the user's preferences. A shape the program set (DECSCUSR)
 * stays until it resets it. */
cadex_status cadex_terminal_set_cursor(cadex_terminal *terminal, uint8_t shape, bool blink);

/* The theme's colors for a terminal, 0xRRGGBB. */
typedef struct {
    uint32_t background;
    uint32_t foreground;
    uint32_t cursor;
    uint32_t ansi[16]; /* 8 normal, then 8 bright */
} cadex_terminal_colors;

_Static_assert(sizeof(cadex_terminal_colors) == 76, "cadex_terminal_colors layout");

/* Sets the theme's colors as the terminal's defaults. What a program changed
 * with OSC 4/10/11 stays; programs asking for colors get these. */
cadex_status cadex_terminal_set_colors(cadex_terminal *terminal, const cadex_terminal_colors *colors);

/* -- Drawing (core/features/terminal/render.zig) -- */

#define CADEX_CELL_BOLD           (1u << 0)
#define CADEX_CELL_ITALIC         (1u << 1)
#define CADEX_CELL_FAINT          (1u << 2)
#define CADEX_CELL_STRIKETHROUGH  (1u << 3)
/* First half of a double-width character: draw it across two cells. */
#define CADEX_CELL_WIDE           (1u << 4)
/* Second half of a wide character: draw nothing. */
#define CADEX_CELL_SPACER         (1u << 5)
/* bg differs from the frame background; otherwise skip drawing it. */
#define CADEX_CELL_HAS_BACKGROUND (1u << 6)
/* Inside the text selection. */
#define CADEX_CELL_SELECTED       (1u << 7)
/* A match of the open search, and the current match. */
#define CADEX_CELL_MATCH          (1u << 11)
#define CADEX_CELL_MATCH_CURRENT  (1u << 12)
/* What the user types at the shell's prompt (after OSC 133 B, until C). */
#define CADEX_CELL_INPUT          (1u << 13)
/* Underline kind: (flags >> CADEX_CELL_UNDERLINE_SHIFT) & 7.
 * 0 none, 1 single, 2 double, 3 curly, 4 dotted, 5 dashed. */
#define CADEX_CELL_UNDERLINE_SHIFT 8

typedef struct {
    uint32_t fg;          /* 0xRRGGBB, inverse already applied */
    uint32_t bg;          /* 0xRRGGBB */
    uint32_t text_offset; /* into cadex_terminal_frame.text */
    uint16_t text_len;    /* UTF-8 bytes; 0 for an empty cell */
    uint16_t flags;       /* CADEX_CELL_* */
} cadex_terminal_cell;

#define CADEX_CURSOR_BLOCK        0
#define CADEX_CURSOR_BAR          1
#define CADEX_CURSOR_UNDERLINE    2
#define CADEX_CURSOR_BLOCK_HOLLOW 3

typedef struct {
    const cadex_terminal_cell *cells; /* rows * cols, row by row */
    const uint8_t *text;              /* UTF-8 of every cell */
    uint32_t text_len;
    uint32_t background;              /* 0xRRGGBB */
    uint32_t foreground;              /* 0xRRGGBB */
    uint32_t cursor_color;            /* valid if has_cursor_color */
    uint16_t cols;
    uint16_t rows;
    uint16_t cursor_x;
    uint16_t cursor_y;
    uint8_t cursor_style;             /* CADEX_CURSOR_* */
    bool cursor_visible;
    bool cursor_blinking;
    bool has_cursor_color;
    /* Rows of history plus screen, and the first row shown. The view is at
     * the bottom when scroll_offset + rows == scroll_total. */
    uint32_t scroll_total;
    uint32_t scroll_offset;
} cadex_terminal_frame;

/* Layout shared with render.zig, which asserts the same sizes. */
_Static_assert(sizeof(cadex_terminal_cell) == 16, "cadex_terminal_cell layout");
_Static_assert(sizeof(cadex_terminal_frame) == 56, "cadex_terminal_frame layout");

/* Captures the screen for drawing. Call only from the thread that draws;
 * the frame stays valid until the next call or cadex_terminal_close. */
cadex_status cadex_terminal_update_frame(cadex_terminal *terminal, const cadex_terminal_frame **out);
/* Whether update_frame also captures the screen's bottom (the active area)
 * while the view shows the history: a Claude pane pins its input box and
 * status line at the pane's foot as the owner scrolls. With Claude in the pane,
 * the empty rows under its box are also left out of the view. */
cadex_status cadex_terminal_set_want_bottom(cadex_terminal *terminal, bool on);
/* The screen's bottom from the last update_frame; *out is NULL when the view
 * was at the bottom or it was not asked for. Valid until the next update_frame. */
cadex_status cadex_terminal_bottom_frame(cadex_terminal *terminal, const cadex_terminal_frame **out);
/* The terminal is off the screen: frees what drawing it keeps. Every frame
 * given before is gone; update_frame builds it again. Main thread only. */
void cadex_terminal_release_frames(cadex_terminal *terminal);
/* A screenful of the history whose first row is `top` (0: the oldest kept;
 * the frame's scroll_offset says where it starts), read without moving the
 * view: the phone keeps the history and scrolls it itself. Valid until the
 * next call. Main thread only. */
cadex_status cadex_terminal_history_frame(cadex_terminal *terminal, uint32_t top, const cadex_terminal_frame **out);
/* The conversation a pane's agent left goes from the history, in the daemon's
 * copy too, and its memory goes back to the system. ALL: a /clear or a compaction. SWITCHED: a
 * /resume inside Claude, with the screen's rows above it too. ABOVE_BANNER and
 * LEADING_BLANK: what each left, once the new conversation is drawn. */
#define CADEX_CLEAR_ALL 0
#define CADEX_CLEAR_ABOVE_BANNER 1
#define CADEX_CLEAR_SWITCHED 2
#define CADEX_CLEAR_LEADING_BLANK 3
cadex_status cadex_terminal_clear_history(cadex_terminal *terminal, uint8_t what);
/* The owner's message in an agent's conversation (agent_message.zig): its first
 * row in the history, the rows it takes (0: none) and how many came after it. */
typedef struct {
    uint32_t row;
    uint32_t rows;
    uint32_t later;
} cadex_terminal_message;
_Static_assert(sizeof(cadex_terminal_message) == 12, "cadex_terminal_message layout");
/* The message that the history's row `top` answers: the last one starting above
 * it, on one of the `count` backgrounds (0xRRGGBB) the agent gives them. None:
 * out->rows is 0 and *text is NULL. Otherwise *text (not NUL-terminated, free
 * with cadex_free) is its start, rows joined by "\n". */
cadex_status cadex_terminal_message_above(cadex_terminal *terminal, uint32_t top, const uint32_t *grounds, size_t count,
                                          cadex_terminal_message *out, uint8_t **text, size_t *text_len);
/* While the program is in a synchronized update (DEC mode 2026) the frame
 * drawn last comes back, for at most 200 ms: the milliseconds left, 0 when
 * not held. Draw again after that long. */
uint32_t cadex_terminal_hold_remaining_ms(cadex_terminal *terminal);
/* Like cadex_terminal_close, but a session the daemon keeps goes on running
 * there (the app quits, the window that saves the spaces goes). */
void cadex_terminal_detach(cadex_terminal *terminal);
/* macOS: makes sure the terminal daemon answers on socket, starting helper
 * (cadex-terminald) when none does; scrollback (or NULL) is the folder where
 * it saves each session's output when the Mac shuts down. */
cadex_status cadex_terminal_daemon_ensure(const char *helper, const char *socket, const char *scrollback);
/* macOS: ends the daemon's sessions whose name starts with prefix, held by
 * no app and not among the count names in claimed (taken back by panes
 * after a launch); closed gets how many (may be NULL). */
cadex_status cadex_terminal_daemon_close_unclaimed(const char *socket, const char *prefix,
                                                   const char *const *claimed, uint32_t count, uint32_t *closed);

/* Visible text, one line per row, not NUL-terminated. Free with cadex_free.
 * Empty screen: *out is NULL and *out_len is 0. */
cadex_status cadex_terminal_copy_text(cadex_terminal *terminal, uint8_t **out, size_t *out_len);

/* -- Scrolling and selection (core/features/terminal/c_api_view.zig) -- */

/* Moves the view through the history by rows; negative goes up. */
cadex_status cadex_terminal_scroll(cadex_terminal *terminal, int32_t rows);

#define CADEX_SCROLL_TOP    0
#define CADEX_SCROLL_BOTTOM 1
cadex_status cadex_terminal_scroll_to(cadex_terminal *terminal, uint8_t where);

/* Where the pointer is, for selection. */
typedef struct {
    double x;               /* pixels from the view's top-left, padding included */
    double y;
    uint16_t col;           /* viewport cell under the pointer, clamped to the grid */
    uint16_t row;
    uint16_t cell_width;    /* pixels */
    uint16_t padding_left;  /* pixels */
    uint32_t view_height;   /* pixels: dragging past it scrolls */
} cadex_terminal_pointer;

_Static_assert(sizeof(cadex_terminal_pointer) == 32, "cadex_terminal_pointer layout");

/* Mouse down. clicks: 1 by cell (a plain click clears the selection), 2 by
 * word, 3 by line. extend: Shift+click moves the far end of the selection. */
cadex_status cadex_terminal_select_press(cadex_terminal *terminal, const cadex_terminal_pointer *pointer,
                                         uint8_t clicks, bool extend);
/* Mouse dragged. *autoscroll: -1 up, 1 down, 0 none; while not 0 and the
 * button is down, call cadex_terminal_select_autoscroll on a timer. */
cadex_status cadex_terminal_select_drag(cadex_terminal *terminal, const cadex_terminal_pointer *pointer,
                                        int8_t *autoscroll);
/* One timer step: scrolls a row and extends the selection. */
cadex_status cadex_terminal_select_autoscroll(cadex_terminal *terminal, const cadex_terminal_pointer *pointer,
                                              int8_t *autoscroll);
cadex_status cadex_terminal_select_release(cadex_terminal *terminal, const cadex_terminal_pointer *pointer);
/* Everything, history included. */
cadex_status cadex_terminal_select_all(cadex_terminal *terminal);
void cadex_terminal_select_clear(cadex_terminal *terminal);
bool cadex_terminal_has_selection(cadex_terminal *terminal);

/* The selected text, not NUL-terminated: lines wrapped by width come back
 * joined, trailing spaces trimmed. Free with cadex_free. No selection:
 * *out is NULL and *out_len is 0. Typing or writing to the terminal clears
 * the selection and scrolls to the bottom. */
cadex_status cadex_terminal_copy_selection(cadex_terminal *terminal, uint8_t **out, size_t *out_len);

/* The selection as an agent (Claude Code, Codex) wrote it, for a pane the app
 * sees one running in: the rows it wrapped itself joined with a space, its
 * real line breaks kept, its "⏺ "/"❯ " and common indent gone
 * (core/features/terminal/agent_copy.zig). Same buffer rules as above. */
cadex_status cadex_terminal_copy_agent_selection(cadex_terminal *terminal, uint8_t **out, size_t *out_len);

/* -- Find (core/features/terminal/search.zig) -- */

/* Starts finding text in the screen and the history (ASCII letters ignore
 * case), replacing any search. len 0 stops it. Matches are marked in the
 * frame with CADEX_CELL_MATCH and CADEX_CELL_MATCH_CURRENT. */
cadex_status cadex_terminal_search_start(cadex_terminal *terminal, const uint8_t *needle, size_t len);
void cadex_terminal_search_stop(cadex_terminal *terminal);

#define CADEX_SEARCH_NEXT     0  /* toward older matches (Enter) */
#define CADEX_SEARCH_PREVIOUS 1  /* toward newer matches (Shift+Enter) */
/* Moves the current match, wrapping, and scrolls to it. *found: false when
 * there are no matches. */
cadex_status cadex_terminal_search_select(cadex_terminal *terminal, uint8_t direction, bool *found);
/* Matches found and the current one counting from 1 (0: none), for "3 de 12". */
cadex_status cadex_terminal_search_counts(cadex_terminal *terminal, uint32_t *total, uint32_t *current);

/* -- Links (core/features/terminal/links.zig) -- */

#define CADEX_LINK_NONE 0
#define CADEX_LINK_URL  1
#define CADEX_LINK_PATH 2

typedef struct {
    uint8_t kind;       /* CADEX_LINK_* */
    uint16_t start_col; /* first and last cell on screen, to underline */
    uint16_t start_row;
    uint16_t end_col;
    uint16_t end_row;
} cadex_terminal_link;

_Static_assert(sizeof(cadex_terminal_link) == 10, "cadex_terminal_link layout");

/* The link at a viewport cell: an OSC 8 hyperlink, or a URL or existing
 * file path in the text (rows wrapped by width are joined). *target, not
 * NUL-terminated, is the URL or absolute path; free with cadex_free. No
 * link: kind CADEX_LINK_NONE and *target NULL. Call from the drawing thread:
 * it refreshes the frame, so a frame pointer taken before is stale. */
cadex_status cadex_terminal_link_at(cadex_terminal *terminal, uint16_t col, uint16_t row,
                                    cadex_terminal_link *out, uint8_t **target, size_t *target_len);

/* -- Mouse for programs, wheel and focus (core/features/terminal/mouse.zig) -- */

#define CADEX_MOUSE_TRACKING_NONE   0  /* select locally */
#define CADEX_MOUSE_TRACKING_CLICKS 1  /* presses and releases */
#define CADEX_MOUSE_TRACKING_DRAG   2  /* plus motion with a button down */
#define CADEX_MOUSE_TRACKING_MOTION 3  /* plus every motion */
uint8_t cadex_terminal_mouse_tracking(cadex_terminal *terminal);

#define CADEX_MOUSE_PRESS   0
#define CADEX_MOUSE_RELEASE 1
#define CADEX_MOUSE_MOTION  2

#define CADEX_MOUSE_BUTTON_NONE   0
#define CADEX_MOUSE_BUTTON_LEFT   1
#define CADEX_MOUSE_BUTTON_RIGHT  2
#define CADEX_MOUSE_BUTTON_MIDDLE 3

typedef struct {
    double x;               /* pixels from the view's top-left */
    double y;
    uint32_t view_width;    /* pixels */
    uint32_t view_height;
    uint16_t cell_width;    /* pixels */
    uint16_t cell_height;
    uint16_t padding;       /* pixels around the grid, the same on every side */
    uint8_t action;         /* CADEX_MOUSE_PRESS, _RELEASE, _MOTION */
    uint8_t button;         /* CADEX_MOUSE_BUTTON_*; motion with a button down is a drag */
    uint8_t mods;           /* CADEX_MOD_* */
} cadex_terminal_mouse_event;

_Static_assert(sizeof(cadex_terminal_mouse_event) == 40, "cadex_terminal_mouse_event layout");

/* A click, release or motion for the program, in the format it set;
 * nothing if it does not track the mouse. */
cadex_status cadex_terminal_mouse(cadex_terminal *terminal, const cadex_terminal_mouse_event *event);

/* The wheel, rows steps (negative is up): wheel reports if the program
 * tracks the mouse, arrow keys on the alternate screen (less, vim), or
 * scrolling the history. */
cadex_status cadex_terminal_wheel(cadex_terminal *terminal, const cadex_terminal_mouse_event *event, int32_t rows);

/* The view gained or lost keyboard focus: CSI I / CSI O if the program
 * asked for focus reports. */
cadex_status cadex_terminal_focus(cadex_terminal *terminal, bool focused);

/* -- Paste (core/features/terminal/paste.zig) -- */

/* Pastes text, encoded for the program: bracketed paste (ESC [ 200 ~ ...
 * ESC [ 201 ~) when it asked for it, newlines as Enter otherwise, control
 * bytes as spaces. Clears the selection and scrolls to the bottom. */
cadex_status cadex_terminal_paste(cadex_terminal *terminal, const uint8_t *bytes, size_t len);

/* False when pasting could run commands unseen: several lines without
 * bracketed paste, or text that ends the bracketed frame early. */
bool cadex_terminal_paste_is_safe(cadex_terminal *terminal, const uint8_t *bytes, size_t len);

/* Paths (NUL-terminated UTF-8) escaped for the shell (single quotes when
 * needed) and joined by spaces. Not NUL-terminated; free with cadex_free.
 * count 0: *out is NULL and *out_len is 0. */
cadex_status cadex_terminal_quote_paths(const char *const *paths, size_t count,
                                        uint8_t **out, size_t *out_len);

/* ---- Search (core/features/search) ------------------------------------ */

typedef struct {
    const uint8_t *text; /* UTF-8, not NUL-terminated */
    size_t len;
} cadex_text;

typedef struct {
    uint32_t index;            /* into the texts passed in */
    int32_t score;             /* higher is better */
    uint32_t positions_offset; /* into cadex_fuzzy_result.positions */
    uint32_t positions_count;  /* one per query character */
} cadex_fuzzy_match;

typedef struct {
    cadex_fuzzy_match *matches; /* best first */
    size_t count;
    uint32_t *positions;        /* byte offsets of the matched characters, to bold */
} cadex_fuzzy_result;

/* Fuzzy-ranks texts against a query: the query's characters must appear in
 * order; case and Portuguese accents do not matter; word starts rank
 * higher. An empty query keeps every text in order. Free the result with
 * cadex_fuzzy_result_free. */
cadex_status cadex_fuzzy_rank(const uint8_t *query, size_t query_len,
                              const cadex_text *texts, size_t count, cadex_fuzzy_result *out);
void cadex_fuzzy_result_free(cadex_fuzzy_result *result);

/* -- File names (⌘P) -- */

/* The file names of a folder (inside an authorized directory) in memory:
 * read on a thread of the core from the first query, nearest the focus
 * first, then kept current by watching the disk.
 * .git, .gitignore'd and (unless show_hidden) hidden paths are left out;
 * symbolic links are not followed. Close with cadex_search_index_close. */
typedef struct cadex_search_index cadex_search_index;
cadex_status cadex_search_index_open(const char *root, bool show_hidden, cadex_search_index **out);
void cadex_search_index_close(cadex_search_index *index);
/* Files indexed so far; *ready (optional) turns true after the first full read.
 * Nothing is read until this or cadex_search_files is called. */
size_t cadex_search_index_count(cadex_search_index *index, bool *ready);
/* The folder the user is in (absolute): the index keeps at most 100 000 names
 * and spends them nearest this folder first; a focus left out reads again.
 * node_modules, caches and build output are never read (Library and AppData
 * neither, when the root is the home folder). */
void cadex_search_index_focus(cadex_search_index *index, const char *folder);
/* True when the workspace was too big to read whole. */
bool cadex_search_index_partial(cadex_search_index *index);

typedef struct {
    uint32_t path_offset; /* into cadex_search_files_result.paths; relative to the root */
    uint32_t path_len;    /* UTF-8, not NUL-terminated */
    int32_t score;
    uint32_t positions_offset; /* into cadex_search_files_result.positions */
    uint32_t positions_count;  /* byte offsets in the path of the matched characters */
} cadex_file_match;

typedef struct {
    cadex_file_match *matches; /* best first */
    size_t count;
    uint8_t *paths;
    uint32_t *positions;
} cadex_search_files_result;

/* The best `limit` paths for a fuzzy query; the file name counts more than
 * its folders. An empty query gives no matches. Fast enough per keystroke. */
cadex_status cadex_search_files(cadex_search_index *index, const uint8_t *query, size_t query_len,
                                size_t limit, cadex_search_files_result *out);
void cadex_search_files_result_free(cadex_search_files_result *result);

/* -- Content (⌘⇧F) -- */

typedef struct cadex_search_content cadex_search_content;

typedef struct {
    bool case_sensitive;
    bool regex;        /* POSIX extended syntax with \d \w \s \b, through TRE (ADR 0013) */
    bool show_hidden;
    uint32_t max_results; /* 0: 2000 */
} cadex_search_content_options;

/* One line with a match; valid only during on_hits. */
typedef struct {
    const char *path;      /* relative to the root, NUL-terminated */
    uint32_t line;         /* 1-based */
    uint32_t column;       /* byte offset of the match in the line */
    const uint8_t *text;   /* the line around the match, at most 240 bytes */
    uint32_t text_len;
    uint32_t match_start;  /* the match inside text */
    uint32_t match_len;
} cadex_search_hit;

typedef struct {
    void *context;
    /* Batches of hits, on the search's thread. Must return quickly. */
    void (*on_hits)(void *context, const cadex_search_hit *hits, size_t count);
    /* The search ended by itself (not called after cancel). truncated:
     * stopped at max_results. files: how many were searched. */
    void (*on_done)(void *context, bool truncated, uint32_t files);
} cadex_search_content_callbacks;

/* Searches the files under root (.gitignore'd, binary and > 2 MB files are
 * skipped; one hit per line). An invalid regex: CADEX_INVALID_ARGUMENT. */
cadex_status cadex_search_content_start(const char *root, const uint8_t *query, size_t query_len,
                                        const cadex_search_content_options *options,
                                        const cadex_search_content_callbacks *callbacks,
                                        cadex_search_content **out);
/* Stops and frees; no callback runs after this returns. Not from inside a
 * callback. NULL is accepted. */
void cadex_search_content_cancel(cadex_search_content *search);

/* ---- Workspace (core/features/workspace) ------------------------------ */

/* Paths go in absolute and NUL-terminated. Paths that come out are
 * canonical (realpath), not NUL-terminated, freed with cadex_free; passing
 * NULL for out skips the copy. */

/* Authorizes an existing directory for this run of the app: file operations
 * and searches only act inside authorized directories. The list only grows. */
cadex_status cadex_workspace_authorize(const char *path, uint8_t **out, size_t *out_len);

/* Whether the path resolves (.., links) inside an authorized directory. */
bool cadex_workspace_is_authorized(const char *path);

/* Authorizes the current directory of a terminal session. Unknown directory:
 * CADEX_NOT_FOUND. */
cadex_status cadex_workspace_authorize_terminal(cadex_terminal *terminal, uint8_t **out, size_t *out_len);

/* The folder the app was opened with: the first of argv[1...] naming an
 * existing directory, relative ones resolved against cwd. macOS flags
 * (-psn_..., -NSKey value) are skipped. None: CADEX_OK with *out NULL. Not
 * authorized by this call. */
cadex_status cadex_workspace_launch_directory(const char *const *argv, size_t argc, const char *cwd,
                                              uint8_t **out, size_t *out_len);

/* The WSL distributions installed (Windows), one per line, not
 * NUL-terminated; free with cadex_free. None: *out NULL (docs/spec/workspace.md). */
cadex_status cadex_workspace_wsl_distros(uint8_t **out, size_t *out_len);

/* A path between Windows and a WSL distro. to_linux: C:\x -> /mnt/c/x and
 * \\wsl.localhost\<d>\y -> /y; otherwise /mnt/c/x -> C:\x and
 * /y -> \\wsl.localhost\<distro>\y. Free with cadex_free. No counterpart:
 * CADEX_NOT_FOUND. */
cadex_status cadex_workspace_wsl_path(const char *distro, const char *path, bool to_linux,
                                      uint8_t **out, size_t *out_len);

/* ---- Explorer (core/features/explorer) -------------------------------- */

/* Every path must resolve inside an authorized directory (Workspace above),
 * or the call returns CADEX_NOT_AUTHORIZED. Paths that come out are
 * canonical, not NUL-terminated, freed with cadex_free. Deleting is the
 * app's (the system Trash). */

#define CADEX_ENTRY_FILE      0
#define CADEX_ENTRY_DIRECTORY 1
#define CADEX_ENTRY_SYMLINK   2
#define CADEX_ENTRY_OTHER     3

typedef struct {
    uint32_t name_offset; /* into cadex_explorer_listing.names */
    uint32_t name_len;    /* UTF-8, not NUL-terminated */
    uint8_t kind;         /* CADEX_ENTRY_* */
    bool link_to_directory; /* a symbolic link to a folder: sorted with folders */
    bool ignored;         /* left out by .gitignore, .ignore or .git/info/exclude */
    uint64_t size;        /* bytes, for files */
} cadex_explorer_entry;

typedef struct {
    cadex_explorer_entry *entries;
    size_t count;
    uint8_t *names;
} cadex_explorer_listing;

/* One folder: folders first, then files, natural order ignoring case
 * (file2 before file10); `.git` is left out. Free with
 * cadex_explorer_listing_free. CADEX_PERMISSION_DENIED: no read access. */
cadex_status cadex_explorer_list(const char *path, cadex_explorer_listing *out);
void cadex_explorer_listing_free(cadex_explorer_listing *listing);

/* Create an empty file or folder; CADEX_ALREADY_EXISTS if the name is taken. */
cadex_status cadex_explorer_create_file(const char *path);
cadex_status cadex_explorer_create_directory(const char *path);

/* New name in the same folder (a plain name, no slash). A taken name is
 * CADEX_ALREADY_EXISTS; a case-only change is allowed. *out: the new path. */
cadex_status cadex_explorer_rename(const char *path, const char *new_name, uint8_t **out, size_t *out_len);

/* Into the folder `destination`, same name. A folder into itself:
 * CADEX_INVALID_ARGUMENT. Taken name: CADEX_ALREADY_EXISTS. */
cadex_status cadex_explorer_move(const char *path, const char *destination, uint8_t **out, size_t *out_len);

/* Copy (folders with everything in them) into `destination`; next to a
 * namesake the copy is "name cópia.ext", then "name cópia 2.ext". */
cadex_status cadex_explorer_copy(const char *path, const char *destination, uint8_t **out, size_t *out_len);

/* A text file's bytes. max_size 0: 10 MB. Above it: CADEX_TOO_LARGE; a NUL
 * byte in the first 8 KB: CADEX_BINARY; a folder: CADEX_INVALID_ARGUMENT. */
cadex_status cadex_explorer_read_text(const char *path, uint64_t max_size, uint8_t **out, size_t *out_len);

/* At most max_size bytes (0: 10 MB) from the start, for a file too big to
 * show whole; *truncated (optional) is true when there is more. */
cadex_status cadex_explorer_read_text_head(const char *path, uint64_t max_size, uint8_t **out, size_t *out_len,
                                           bool *truncated);

/* Saves the bytes over the file, or creates it: written next to it and
 * renamed over, keeping its permissions. A symbolic link keeps pointing
 * to the replaced file. */
cadex_status cadex_explorer_write_text(const char *path, const uint8_t *data, size_t len);

/* -- Watching (FSEvents) -- */

typedef struct cadex_explorer_watcher cadex_explorer_watcher;

typedef struct {
    const char *path; /* the folder whose contents changed, canonical */
    bool subtree;     /* detail was lost: read everything below again */
} cadex_explorer_change;

/* Watches a folder and everything below it. on_change runs on the core's
 * watcher queue, each changed folder once per batch (~100 ms of changes);
 * it must return quickly, copy what it keeps, and not call
 * cadex_explorer_watch_stop. */
cadex_status cadex_explorer_watch(const char *path, void *context,
                                  void (*on_change)(void *context, const cadex_explorer_change *changes, size_t count),
                                  cadex_explorer_watcher **out);
/* No callback runs after this returns. NULL is accepted. */
void cadex_explorer_watch_stop(cadex_explorer_watcher *watcher);

/* ---- Editor (core/features/editor) ----------------------------------- */

/* Syntax colors and folds with tree-sitter (ADR 0006). Offsets are in units
 * of the text's encoding: bytes for UTF-8, code units for UTF-16 (the
 * encoding of NSString, so ranges map straight to NSRange). */

#define CADEX_TEXT_UTF8  0
#define CADEX_TEXT_UTF16 1 /* little-endian */

/* What a colored span is; the app picks the theme color. */
#define CADEX_TOKEN_KEYWORD     1
#define CADEX_TOKEN_STRING      2
#define CADEX_TOKEN_NUMBER      3
#define CADEX_TOKEN_COMMENT     4
#define CADEX_TOKEN_FUNCTION    5
#define CADEX_TOKEN_TYPE        6
#define CADEX_TOKEN_CONSTANT    7
#define CADEX_TOKEN_PROPERTY    8
#define CADEX_TOKEN_OPERATOR    9
#define CADEX_TOKEN_PUNCTUATION 10
#define CADEX_TOKEN_VARIABLE    11 /* builtins and parameters */
#define CADEX_TOKEN_TAG         12
#define CADEX_TOKEN_ATTRIBUTE   13
#define CADEX_TOKEN_ESCAPE      14
#define CADEX_TOKEN_HEADING     15
#define CADEX_TOKEN_LINK        16
#define CADEX_TOKEN_EMPHASIS    17

typedef struct cadex_editor_document cadex_editor_document;

typedef struct {
    uint32_t start;
    uint32_t end;
    uint8_t kind; /* CADEX_TOKEN_* */
} cadex_editor_span;

typedef struct {
    uint32_t start_row; /* 0-based */
    uint32_t end_row;   /* last row inside the region */
} cadex_editor_fold;

/* Parses the text with the language of file_name (by extension and a few
 * names). Unknown languages and texts above 1 MB are plain: no spans, no
 * folds. The text is copied. Close with cadex_editor_close. */
cadex_status cadex_editor_open(const char *file_name, const void *text, size_t len_bytes, uint8_t encoding,
                               cadex_editor_document **out);
void cadex_editor_close(cadex_editor_document *document);
/* "Zig", "TypeScript"...; NULL for plain text. Static, not freed. */
const char *cadex_editor_language(cadex_editor_document *document);

/* Replaces [start, old_end) with text (same encoding) and reparses only what
 * changed. *changed_start..*changed_end: the range to recolor. */
cadex_status cadex_editor_edit(cadex_editor_document *document, uint32_t start, uint32_t old_end,
                               const void *text, size_t len_bytes, uint32_t *changed_start, uint32_t *changed_end);

/* Non-overlapping colored spans in [start, end), in order. Free *out with
 * cadex_free (NULL when there are none). */
cadex_status cadex_editor_highlights(cadex_editor_document *document, uint32_t start, uint32_t end,
                                     cadex_editor_span **out, size_t *count);

/* Foldable regions of the whole text, by start row. Free with cadex_free. */
cadex_status cadex_editor_folds(cadex_editor_document *document, cadex_editor_fold **out, size_t *count);

/* ---- Markdown (core/features/markdown) ------------------------------- */

/* The rendered page's HTML body (md4c, ADR 0010): GitHub anchors, colored
 * code, `[[Note]]` as href="cadex-wiki:Note", raw HTML sanitized. Free with
 * cadex_free. */
cadex_status cadex_markdown_render(const uint8_t *text, size_t len, uint8_t **out, size_t *out_len);

/* The headings and links of the notes of a folder, kept current from the
 * disk. Nothing is read until the first query (any call below); then at most
 * 5 000 notes, nearest the focus first. Answers are lines of tab-separated
 * fields (free with cadex_free); paths in and out are absolute. */
typedef struct cadex_markdown_index cadex_markdown_index;
cadex_status cadex_markdown_index_open(const char *root, cadex_markdown_index **out);
void cadex_markdown_index_close(cadex_markdown_index *index);
/* The folder of the note in use (absolute): a focus left out reads again. */
void cadex_markdown_index_focus(cadex_markdown_index *index, const char *folder);
bool cadex_markdown_index_ready(cadex_markdown_index *index);
/* One note path (relative to the root) per line. */
cadex_status cadex_markdown_notes(cadex_markdown_index *index, uint8_t **out, size_t *out_len);
/* "level \t line \t anchor \t text" per heading. CADEX_NOT_FOUND: not indexed. */
cadex_status cadex_markdown_headings(cadex_markdown_index *index, const char *path, uint8_t **out, size_t *out_len);
/* The links of an unsaved text (UTF-8) of the note at path: "start \t end
 * \t kind \t broken \t target \t line" per link. start/end in UTF-16 units;
 * kind 0 file, 1 wiki, 2 web; broken 0/1; target absolute or empty; line of
 * the heading named, 0 if none. */
cadex_status cadex_markdown_links(cadex_markdown_index *index, const char *path, const uint8_t *text, size_t len,
                                  uint8_t **out, size_t *out_len);
/* The notes linking to path: "absolute path \t line" per link. */
cadex_status cadex_markdown_backlinks(cadex_markdown_index *index, const char *path, uint8_t **out, size_t *out_len);
/* Where a destination written in the note at path goes (wiki: a note
 * name): "absolute path \t line \t broken". CADEX_NOT_FOUND: nowhere. */
cadex_status cadex_markdown_resolve(cadex_markdown_index *index, const char *path, const char *destination, bool wiki,
                                    uint8_t **out, size_t *out_len);

/* ---- Source control (core/features/source-control) ------------------- */

/* Everything runs the user's `git` (time limit, no password prompt, C
 * locale), only inside an authorized folder. Listings are lines of
 * tab-separated fields; a failed action returns CADEX_IO_FAILED with git's
 * message in *message (free with cadex_free). Paths in lists are relative
 * to the repository. */

bool cadex_git_available(void);
/* The repository's top folder; CADEX_NOT_FOUND when not in one. */
cadex_status cadex_git_root(const char *folder, uint8_t **out, size_t *out_len);
/* First line "branch \t oid \t upstream \t ahead \t behind" (branch empty when
 * detached, oid "(initial)" before the first commit); then per path "kind \t X
 * \t Y \t path \t orig": kind 0 changed, 1 renamed, 2 conflict, 3 untracked;
 * X/Y the index and work-tree letters (M A D R C T U ? .). */
cadex_status cadex_git_status(const char *repo, uint8_t **out, size_t *out_len);
cadex_status cadex_git_stage(const char *repo, const char *const *paths, size_t count, uint8_t **message, size_t *message_len);
cadex_status cadex_git_unstage(const char *repo, const char *const *paths, size_t count, uint8_t **message, size_t *message_len);
/* Drops work-tree changes of tracked paths (untracked ones: the Trash). */
cadex_status cadex_git_discard(const char *repo, const char *const *paths, size_t count, uint8_t **message, size_t *message_len);
/* Commits the staged changes, or every change with all. */
cadex_status cadex_git_commit(const char *repo, const char *text, bool all, uint8_t **message, size_t *message_len);
cadex_status cadex_git_fetch(const char *repo, uint8_t **message, size_t *message_len);
/* Fast-forward only: diverged branches are refused with a message. */
cadex_status cadex_git_pull(const char *repo, uint8_t **message, size_t *message_len);
/* Never forces. publish: push this branch to origin and track it; NULL: the upstream. */
cadex_status cadex_git_push(const char *repo, const char *publish, uint8_t **message, size_t *message_len);
/* "local \t name" / "remote \t name" per line, the current branch first. */
cadex_status cadex_git_branches(const char *repo, uint8_t **out, size_t *out_len);
/* remote: name is origin/x; a local branch x tracking it is created. */
cadex_status cadex_git_switch(const char *repo, const char *name, bool remote, uint8_t **message, size_t *message_len);
cadex_status cadex_git_init(const char *folder, uint8_t **message, size_t *message_len);

typedef struct {
    uint8_t *before; size_t before_len; /* HEAD (staged) or the index */
    uint8_t *after; size_t after_len;   /* the index (staged) or the disk */
    uint8_t *patch; size_t patch_len;   /* git diff of the path */
    bool binary;
    bool too_large; /* a side above 2 MB */
} cadex_git_diff_sides;
/* orig: the old name of a rename, or NULL. Free with cadex_git_diff_free. */
cadex_status cadex_git_diff(const char *repo, const char *path, const char *orig, bool staged, cadex_git_diff_sides *out);
/* A file as commit sha changed it: its first parent's version (nothing
 * for a root commit) and the commit's, and the patch. */
cadex_status cadex_git_diff_commit(const char *repo, const char *sha, const char *path, const char *orig, cadex_git_diff_sides *out);
void cadex_git_diff_free(cadex_git_diff_sides *diff);

/* The review (plan 21): a worktree against a base, or two tips. The base's
 * sha: the merge-base of HEAD with start (the task's start branch, or
 * NULL), else with the default branch; CADEX_NOT_FOUND when none. */
cadex_status cadex_git_review_base(const char *repo, const char *start, uint8_t **out, size_t *out_len);
/* "status \t added \t removed \t path \t orig" per file (A M D R T, ? new;
 * counts "-" for a binary). to NULL: the work tree and its new files. */
cadex_status cadex_git_review_files(const char *repo, const char *base, const char *to, uint8_t **out, size_t *out_len);
/* One file against base (and to, or the disk). Free with cadex_git_diff_free. */
cadex_status cadex_git_review_diff(const char *repo, const char *base, const char *to, const char *path, const char *orig, cadex_git_diff_sides *out);
/* Partial staging: the patch to pick lines from (unstaged, or staged), then
 * apply only the lines picked (indices into the patch split on '\n'). */
cadex_status cadex_git_review_patch(const char *repo, const char *path, bool staged, uint8_t **out, size_t *out_len);
cadex_status cadex_git_review_apply(const char *repo, const uint8_t *patch, size_t patch_len, const size_t *lines, size_t count, bool unstage, uint8_t **message, size_t *message_len);
/* A version's bytes, whole (images, a conflict's stages): rev a commit, ""
 * the index, ":1" ":2" ":3" a conflict's base, ours and theirs. */
cadex_status cadex_git_show_blob(const char *repo, const char *rev, const char *path, uint8_t **out, size_t *out_len);
/* Conflict blocks: "start \t ours_start \t ours_end \t base_start \t base_end \t
 * theirs_start \t theirs_end \t end" per block (0-based, ends exclusive,
 * base -1 -1 when absent); resolve one (choice 0 ours, 1 theirs, 2 both);
 * the first marker line left (1-based, 0 none); save and stage. */
cadex_status cadex_git_conflict_blocks(const uint8_t *text, size_t len, uint8_t **out, size_t *out_len);
cadex_status cadex_git_conflict_resolve(const uint8_t *text, size_t len, size_t which, uint8_t choice, uint8_t **out, size_t *out_len);
size_t cadex_git_conflict_marker(const uint8_t *text, size_t len);
cadex_status cadex_git_mark_resolved(const char *repo, const char *path, const uint8_t *text, size_t len, uint8_t **message, size_t *message_len);

/* ---- Git history (core/features/git-history) ------------------------- */

/* The log in pages, newest first, children before parents. Without a query,
 * each line carries the graph's lanes, continued from the page before.
 * Close with cadex_history_close. */
typedef struct cadex_history cadex_history;
/* query NULL or "": every commit with the graph (current_only: only what HEAD
 * reaches); otherwise the commits whose subject, author or sha match. */
cadex_status cadex_history_open(const char *repo, const char *query, bool current_only, cadex_history **out);
/* The next count commits (empty when the log ended), one per line:
 * "sha \t parents \t author \t email \t unix time \t refs \t subject \t column
 * \t color \t top \t bottom". parents are space-separated; column -1 without
 * a graph; top: segments "from,to,color" (space-separated) from a lane at the
 * row's top to the middle; bottom: from the middle to a lane at the bottom. */
cadex_status cadex_history_next(cadex_history *log, size_t count, uint8_t **out, size_t *out_len);
void cadex_history_close(cadex_history *log);
/* "parents \x1e message \x1e" then per file "letter \t added \t removed \t path
 * \t old path" (added/removed "-" for binary). A merge is compared with its
 * first parent. */
cadex_status cadex_history_details(const char *repo, const char *sha, uint8_t **out, size_t *out_len);
/* The commit's web page on origin (GitHub, GitLab, Bitbucket, Gitea...);
 * CADEX_NOT_FOUND without a known remote. */
cadex_status cadex_history_remote_url(const char *repo, const char *sha, uint8_t **out, size_t *out_len);

#ifdef __cplusplus
}
#endif

/* ---- worktrees: a task's worktree (docs/spec/worktrees.md) ---- */

/* The branch a task's name becomes ("Corrigir login" -> "corrigir-login"). Free with cadex_free. */
cadex_status cadex_worktrees_branch_name(const char *name, uint8_t **out, size_t *out_len);
/* "path \t branch \t head" per worktree, the main one first. */
cadex_status cadex_worktrees_list(const char *repo, uint8_t **out, size_t *out_len);
/* A new branch from base in a new worktree at path, whose parent folder must
 * be authorized. CADEX_IO_FAILED: git refused, its message in *message. */
cadex_status cadex_worktrees_create(const char *repo, const char *path, const char *branch, const char *base,
                                    uint8_t **message, size_t *message_len);
/* Copies what .worktreeinclude names among the files git does not track;
 * *copied counts them, *unmatched lists the lines that matched nothing. */
cadex_status cadex_worktrees_copy_includes(const char *repo, const char *worktree, size_t *copied,
                                           uint8_t **unmatched, size_t *unmatched_len);
/* What taking the worktree away would lose, one per line: changed files, then
 * "commit <oid> <subject>" for commits on no other branch. Empty: safe. */
cadex_status cadex_worktrees_what_would_be_lost(const char *path, const char *branch, uint8_t **out, size_t *out_len);
/* Takes the worktree away and, with branch not NULL, its branch when merged. */
cadex_status cadex_worktrees_remove(const char *repo, const char *path, const char *branch,
                                    uint8_t **message, size_t *message_len);
/* git worktree prune: forgets the worktrees whose folder is gone (a race's
 * discarded ones, sent to the Trash; plan 24). */
cadex_status cadex_worktrees_prune(const char *repo, uint8_t **message, size_t *message_len);
/* git branch -D: a branch, merged or not; the app asks first. */
cadex_status cadex_worktrees_delete_branch(const char *repo, const char *branch, uint8_t **message, size_t *message_len);

#endif /* CADEX_H */
