#ifndef TINTA_BRIDGE_H
#define TINTA_BRIDGE_H

#include <stddef.h>
#include <stdint.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct TintaDoc TintaDoc;
typedef struct TintaNode TintaNode;
typedef struct TintaMermaidLayout TintaMermaidLayout;

// Matches qmd::ElementType order in vendor/include/markdown.h
typedef enum TintaElementType {
    TINTA_ELEM_DOCUMENT = 0,
    TINTA_ELEM_PARAGRAPH,
    TINTA_ELEM_HEADING,
    TINTA_ELEM_CODE_BLOCK,
    TINTA_ELEM_MERMAID_DIAGRAM,
    TINTA_ELEM_BLOCK_QUOTE,
    TINTA_ELEM_LIST,
    TINTA_ELEM_LIST_ITEM,
    TINTA_ELEM_HORIZONTAL_RULE,
    TINTA_ELEM_TABLE,
    TINTA_ELEM_TABLE_ROW,
    TINTA_ELEM_TABLE_CELL,
    TINTA_ELEM_HTML_BLOCK,
    TINTA_ELEM_TEXT,
    TINTA_ELEM_CODE,
    TINTA_ELEM_EMPHASIS,
    TINTA_ELEM_STRONG,
    TINTA_ELEM_LINK,
    TINTA_ELEM_IMAGE,
    TINTA_ELEM_SOFT_BREAK,
    TINTA_ELEM_HARD_BREAK,
    TINTA_ELEM_RUBY,
    TINTA_ELEM_RUBY_TEXT,
    TINTA_ELEM_ANCHOR,
    TINTA_ELEM_PROPERTIES,
    TINTA_ELEM_FOOTNOTES,
    TINTA_ELEM_FOOTNOTE_DEFINITION,
    TINTA_ELEM_FOOTNOTE_REFERENCE,
    TINTA_ELEM_FOOTNOTE_BACKLINK,
    TINTA_ELEM_HIGHLIGHT,
    TINTA_ELEM_SUPERSCRIPT,
    TINTA_ELEM_SUBSCRIPT,
    TINTA_ELEM_STRIKETHROUGH,
    TINTA_ELEM_UNDERLINE,
    TINTA_ELEM_MATH_INLINE,
    TINTA_ELEM_MATH_DISPLAY,
    TINTA_ELEM_FIGURE,
    TINTA_ELEM_CAPTION,
    TINTA_ELEM_CITATION,
    TINTA_ELEM_CROSS_REFERENCE,
    TINTA_ELEM_BIBLIOGRAPHY,
    TINTA_ELEM_BIB_ENTRY
} TintaElementType;

// Markdown parsing API
TintaDoc* tinta_doc_parse(const char* utf8, size_t len);
void tinta_doc_free(TintaDoc* doc);
bool tinta_doc_success(const TintaDoc* doc);
uint64_t tinta_doc_parse_time_us(const TintaDoc* doc);
const TintaNode* tinta_doc_root(const TintaDoc* doc);

// AST node inspection
TintaElementType tinta_node_type(const TintaNode* node);
const char* tinta_node_text(const TintaNode* node);
const char* tinta_node_url(const TintaNode* node);
const char* tinta_node_title(const TintaNode* node);
const char* tinta_node_language(const TintaNode* node);
int tinta_node_level(const TintaNode* node);
bool tinta_node_ordered(const TintaNode* node);
int tinta_node_start(const TintaNode* node);
bool tinta_node_is_task(const TintaNode* node);
bool tinta_node_task_checked(const TintaNode* node);
bool tinta_node_is_header(const TintaNode* node);
uint16_t tinta_node_col_span(const TintaNode* node);
uint16_t tinta_node_row_span(const TintaNode* node);
int tinta_node_align(const TintaNode* node);
int tinta_node_col_count(const TintaNode* node);
int tinta_node_alert_kind(const TintaNode* node);
size_t tinta_node_source_offset(const TintaNode* node);

size_t tinta_node_child_count(const TintaNode* node);
const TintaNode* tinta_node_child_at(const TintaNode* node, size_t index);

// Frontmatter properties (on TINTA_ELEM_PROPERTIES node)
size_t tinta_node_property_count(const TintaNode* node);
const char* tinta_node_property_key(const TintaNode* node, size_t index);
const char* tinta_node_property_text(const TintaNode* node, size_t index);

// Mermaid flowchart layout API
typedef enum TintaMermaidShape {
    TINTA_SHAPE_RECTANGLE = 0,
    TINTA_SHAPE_ROUNDED_RECTANGLE,
    TINTA_SHAPE_DIAMOND,
    TINTA_SHAPE_STADIUM,
    TINTA_SHAPE_CIRCLE,
    TINTA_SHAPE_HEXAGON,
    TINTA_SHAPE_ASYMMETRIC
} TintaMermaidShape;

typedef struct TintaMermaidSize {
    float width;
    float height;
} TintaMermaidSize;

typedef struct TintaMermaidPoint {
    float x;
    float y;
} TintaMermaidPoint;

typedef void (*TintaMeasureCallback)(const char* text, bool is_edge_label,
                                     float* out_width, float* out_height,
                                     void* user_ctx);

TintaMermaidLayout* tinta_mermaid_layout(const char* utf8, size_t len,
                                         float scale,
                                         TintaMeasureCallback measure_cb,
                                         void* user_ctx);
void tinta_mermaid_free(TintaMermaidLayout* layout);
bool tinta_mermaid_success(const TintaMermaidLayout* layout);
float tinta_mermaid_width(const TintaMermaidLayout* layout);
float tinta_mermaid_height(const TintaMermaidLayout* layout);

size_t tinta_mermaid_node_count(const TintaMermaidLayout* layout);
void tinta_mermaid_node_rect(const TintaMermaidLayout* layout, size_t index,
                             float* x, float* y, float* w, float* h);
const char* tinta_mermaid_node_label(const TintaMermaidLayout* layout, size_t index);
TintaMermaidShape tinta_mermaid_node_shape(const TintaMermaidLayout* layout, size_t index);
bool tinta_mermaid_node_has_fill(const TintaMermaidLayout* layout, size_t index, uint32_t* out_rgb);
bool tinta_mermaid_node_has_stroke(const TintaMermaidLayout* layout, size_t index, uint32_t* out_rgb);

size_t tinta_mermaid_group_count(const TintaMermaidLayout* layout);
bool tinta_mermaid_group_rect(const TintaMermaidLayout* layout, size_t index,
                              float* x, float* y, float* w, float* h);
const char* tinta_mermaid_group_label(const TintaMermaidLayout* layout, size_t index);

size_t tinta_mermaid_edge_count(const TintaMermaidLayout* layout);
size_t tinta_mermaid_edge_point_count(const TintaMermaidLayout* layout, size_t edge_index);
TintaMermaidPoint tinta_mermaid_edge_point(const TintaMermaidLayout* layout, size_t edge_index, size_t pt_index);
bool tinta_mermaid_edge_directed(const TintaMermaidLayout* layout, size_t edge_index);
bool tinta_mermaid_edge_dashed(const TintaMermaidLayout* layout, size_t edge_index);
bool tinta_mermaid_edge_has_label(const TintaMermaidLayout* layout, size_t edge_index,
                                  float* x, float* y, float* w, float* h);
const char* tinta_mermaid_edge_label(const TintaMermaidLayout* layout, size_t edge_index);

// LaTeX math AST API
typedef struct TintaMathDoc TintaMathDoc;
typedef struct TintaMathNode TintaMathNode;

typedef enum TintaMathKind {
    TINTA_MATH_ROW = 0,
    TINTA_MATH_SYM,
    TINTA_MATH_FRAC,
    TINTA_MATH_SCRIPT,
    TINTA_MATH_DELIM,
    TINTA_MATH_DECO,
    TINTA_MATH_SPACE,
    TINTA_MATH_GRID,
    TINTA_MATH_STACK,
    TINTA_MATH_PHANTOM,
    TINTA_MATH_MIDDLE
} TintaMathKind;

TintaMathDoc* tinta_math_parse(const char* utf8, size_t len);
void tinta_math_free(TintaMathDoc* doc);
const TintaMathNode* tinta_math_root(const TintaMathDoc* doc);

TintaMathKind tinta_math_node_kind(const TintaMathNode* node);
const char* tinta_math_node_text(const TintaMathNode* node);
uint32_t tinta_math_node_open_delim(const TintaMathNode* node);
uint32_t tinta_math_node_close_delim(const TintaMathNode* node);
int tinta_math_node_deco_kind(const TintaMathNode* node);
bool tinta_math_node_roman(const TintaMathNode* node);
bool tinta_math_node_bold(const TintaMathNode* node);
bool tinta_math_node_large_op(const TintaMathNode* node);
bool tinta_math_node_limit_op(const TintaMathNode* node);
bool tinta_math_node_no_bar(const TintaMathNode* node);
float tinta_math_node_space(const TintaMathNode* node);
size_t tinta_math_node_kid_count(const TintaMathNode* node);
const TintaMathNode* tinta_math_node_kid_at(const TintaMathNode* node, size_t index);
size_t tinta_math_node_grid_row_count(const TintaMathNode* node);
size_t tinta_math_node_grid_col_count(const TintaMathNode* node, size_t row);
const TintaMathNode* tinta_math_node_grid_cell(const TintaMathNode* node, size_t row, size_t col);

#ifdef __cplusplus
}
#endif

#endif // TINTA_BRIDGE_H
