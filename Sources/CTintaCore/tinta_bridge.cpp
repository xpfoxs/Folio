#include "tinta_bridge.h"
#include "markdown.h"
#include "frontmatter.h"
#include "mermaid.h"
#include "math_parser.h"
#include <algorithm>
#include <cmath>
#include <memory>
#include <string>
#include <vector>

struct TintaDoc {
    qmd::ParseResult result;
};

struct TintaMermaidLayout {
    bool success = false;
    mermaid::Diagram diagram;
    mermaid::Placement placement;
    float width = 0.0f;
    float height = 0.0f;
};

static const qmd::Element* as_elem(const TintaNode* node) {
    return reinterpret_cast<const qmd::Element*>(node);
}

static const TintaNode* as_node(const qmd::Element* elem) {
    return reinterpret_cast<const TintaNode*>(elem);
}

extern "C" {

TintaDoc* tinta_doc_parse(const char* utf8, size_t len) {
    auto* doc = new TintaDoc();
    qmd::MarkdownParser parser;
    if (utf8 && len > 0) {
        std::string input(utf8, len);
        fm::Document fmDoc = fm::parse(input);
        if (fmDoc.present && fmDoc.end <= input.size()) {
            doc->result = parser.parse(input.substr(fmDoc.end));
            if (doc->result.root && !fmDoc.properties.empty()) {
                auto propsElem = std::make_shared<qmd::Element>(qmd::ElementType::Properties);
                propsElem->parent = doc->result.root.get();
                propsElem->properties = std::move(fmDoc.properties);
                doc->result.root->children.insert(doc->result.root->children.begin(), propsElem);
            }
        } else {
            doc->result = parser.parse(input);
        }
    } else {
        doc->result = parser.parse(std::string());
    }
    return doc;
}

void tinta_doc_free(TintaDoc* doc) {
    delete doc;
}

bool tinta_doc_success(const TintaDoc* doc) {
    return doc && doc->result.success && doc->result.root != nullptr;
}

uint64_t tinta_doc_parse_time_us(const TintaDoc* doc) {
    return doc ? static_cast<uint64_t>(doc->result.parseTimeUs) : 0;
}

const TintaNode* tinta_doc_root(const TintaDoc* doc) {
    if (!doc || !doc->result.root) return nullptr;
    return as_node(doc->result.root.get());
}

TintaElementType tinta_node_type(const TintaNode* node) {
    if (!node) return TINTA_ELEM_DOCUMENT;
    return static_cast<TintaElementType>(as_elem(node)->type);
}

const char* tinta_node_text(const TintaNode* node) {
    return node ? as_elem(node)->text.c_str() : "";
}

const char* tinta_node_url(const TintaNode* node) {
    return node ? as_elem(node)->url.c_str() : "";
}

const char* tinta_node_title(const TintaNode* node) {
    return node ? as_elem(node)->title.c_str() : "";
}

const char* tinta_node_language(const TintaNode* node) {
    return node ? as_elem(node)->language.c_str() : "";
}

int tinta_node_level(const TintaNode* node) {
    return node ? as_elem(node)->level : 0;
}

bool tinta_node_ordered(const TintaNode* node) {
    return node ? as_elem(node)->ordered : false;
}

int tinta_node_start(const TintaNode* node) {
    return node ? as_elem(node)->start : 1;
}

bool tinta_node_is_task(const TintaNode* node) {
    return node ? as_elem(node)->isTask : false;
}

bool tinta_node_task_checked(const TintaNode* node) {
    return node ? as_elem(node)->taskChecked : false;
}

bool tinta_node_is_header(const TintaNode* node) {
    return node ? as_elem(node)->header : false;
}

uint16_t tinta_node_col_span(const TintaNode* node) {
    return node ? as_elem(node)->colSpan : 1;
}

uint16_t tinta_node_row_span(const TintaNode* node) {
    return node ? as_elem(node)->rowSpan : 1;
}

int tinta_node_align(const TintaNode* node) {
    return node ? as_elem(node)->align : 0;
}

int tinta_node_col_count(const TintaNode* node) {
    return node ? as_elem(node)->col_count : 0;
}

int tinta_node_alert_kind(const TintaNode* node) {
    return node ? as_elem(node)->alertKind : 0;
}

size_t tinta_node_source_offset(const TintaNode* node) {
    return node ? as_elem(node)->sourceOffset : SIZE_MAX;
}

size_t tinta_node_child_count(const TintaNode* node) {
    return node ? as_elem(node)->children.size() : 0;
}

const TintaNode* tinta_node_child_at(const TintaNode* node, size_t index) {
    if (!node) return nullptr;
    const auto& ch = as_elem(node)->children;
    if (index >= ch.size()) return nullptr;
    return as_node(ch[index].get());
}

size_t tinta_node_property_count(const TintaNode* node) {
    return node ? as_elem(node)->properties.size() : 0;
}

const char* tinta_node_property_key(const TintaNode* node, size_t index) {
    if (!node) return "";
    const auto& props = as_elem(node)->properties;
    return index < props.size() ? props[index].key.c_str() : "";
}

const char* tinta_node_property_text(const TintaNode* node, size_t index) {
    if (!node) return "";
    const auto& props = as_elem(node)->properties;
    return index < props.size() ? props[index].text.c_str() : "";
}

TintaMermaidLayout* tinta_mermaid_layout(const char* utf8, size_t len,
                                         float scale,
                                         TintaMeasureCallback measure_cb,
                                         void* user_ctx) {
    auto* out = new TintaMermaidLayout();
    if (!utf8 || len == 0) return out;

    auto parsed = mermaid::parse(std::string_view(utf8, len));
    if (!parsed.success || parsed.diagram.nodes.empty()) {
        return out;
    }

    out->diagram = std::move(parsed.diagram);
    mermaid::LayoutOptions opts = mermaid::drawingOptions(scale > 0.0f ? scale : 1.0f);

    std::vector<mermaid::Size> nodeSizes;
    nodeSizes.reserve(out->diagram.nodes.size());
    for (const auto& n : out->diagram.nodes) {
        float w = 80.0f, h = 36.0f;
        if (measure_cb) {
            measure_cb(n.label.c_str(), false, &w, &h, user_ctx);
        }
        float padX = 28.0f * scale;
        float padY = 16.0f * scale;
        if (n.shape == mermaid::NodeShape::Diamond) {
            padX = 42.0f * scale;
            padY = 28.0f * scale;
        } else if (n.shape == mermaid::NodeShape::Circle) {
            float d = std::max(w + padX, h + padY);
            w = d;
            h = d;
            nodeSizes.push_back({w, h});
            continue;
        } else if (n.shape == mermaid::NodeShape::Asymmetric) {
            padX += (h + padY) * 0.5f;
        }
        nodeSizes.push_back({std::max(44.0f * scale, w + padX), std::max(30.0f * scale, h + padY)});
    }

    opts.groupTitles.reserve(out->diagram.subgraphs.size());
    for (const auto& sg : out->diagram.subgraphs) {
        float w = 0.0f, h = 0.0f;
        if (measure_cb && !sg.label.empty()) {
            measure_cb(sg.label.c_str(), false, &w, &h, user_ctx);
            w += 24.0f * scale;
        }
        opts.groupTitles.push_back(w);
    }

    opts.edgeLabels.reserve(out->diagram.edges.size());
    for (const auto& e : out->diagram.edges) {
        if (e.label.empty()) {
            opts.edgeLabels.push_back({0.0f, 0.0f});
        } else {
            float w = 40.0f, h = 20.0f;
            if (measure_cb) {
                measure_cb(e.label.c_str(), true, &w, &h, user_ctx);
            }
            opts.edgeLabels.push_back({w + 12.0f * scale, h + 6.0f * scale});
        }
    }

    auto laid = mermaid::layout(out->diagram, nodeSizes, opts);

    // Compute full bounding box (nodes + groups)
    float minX = 0.0f, minY = 0.0f, maxX = laid.width, maxY = laid.height;
    bool any = !laid.nodes.empty();
    if (any) {
        minX = 1e9f; minY = 1e9f; maxX = -1e9f; maxY = -1e9f;
        for (const auto& r : laid.nodes) {
            minX = std::min(minX, r.left);
            minY = std::min(minY, r.top);
            maxX = std::max(maxX, r.right);
            maxY = std::max(maxY, r.bottom);
        }
        for (const auto& g : laid.groups) {
            if (!mermaid::isEmpty(g)) {
                minX = std::min(minX, g.left);
                minY = std::min(minY, g.top);
                maxX = std::max(maxX, g.right);
                maxY = std::max(maxY, g.bottom);
            }
        }
    }

    float pad = 16.0f * scale;
    float originX = pad - minX;
    float originY = pad - minY;
    out->placement = mermaid::place(out->diagram, laid, opts, originX, originY);

    // Also include edge routes and edge labels in bounds
    float finalMaxX = maxX + originX;
    float finalMaxY = maxY + originY;
    for (const auto& er : out->placement.edges) {
        for (const auto& pt : er.points) {
            finalMaxX = std::max(finalMaxX, pt.x + pad);
            finalMaxY = std::max(finalMaxY, pt.y + pad);
        }
        if (er.hasLabel) {
            finalMaxX = std::max(finalMaxX, er.label.right + pad);
            finalMaxY = std::max(finalMaxY, er.label.bottom + pad);
        }
    }

    out->width = std::max(1.0f, finalMaxX + pad);
    out->height = std::max(1.0f, finalMaxY + pad);
    out->success = true;
    return out;
}

void tinta_mermaid_free(TintaMermaidLayout* layout) {
    delete layout;
}

bool tinta_mermaid_success(const TintaMermaidLayout* layout) {
    return layout && layout->success;
}

float tinta_mermaid_width(const TintaMermaidLayout* layout) {
    return layout ? layout->width : 0.0f;
}

float tinta_mermaid_height(const TintaMermaidLayout* layout) {
    return layout ? layout->height : 0.0f;
}

size_t tinta_mermaid_node_count(const TintaMermaidLayout* layout) {
    return layout ? layout->placement.nodes.size() : 0;
}

void tinta_mermaid_node_rect(const TintaMermaidLayout* layout, size_t index,
                             float* x, float* y, float* w, float* h) {
    if (!layout || index >= layout->placement.nodes.size()) return;
    const auto& r = layout->placement.nodes[index];
    if (x) *x = r.left;
    if (y) *y = r.top;
    if (w) *w = r.right - r.left;
    if (h) *h = r.bottom - r.top;
}

const char* tinta_mermaid_node_label(const TintaMermaidLayout* layout, size_t index) {
    if (!layout || index >= layout->diagram.nodes.size()) return "";
    return layout->diagram.nodes[index].label.c_str();
}

TintaMermaidShape tinta_mermaid_node_shape(const TintaMermaidLayout* layout, size_t index) {
    if (!layout || index >= layout->diagram.nodes.size()) return TINTA_SHAPE_RECTANGLE;
    return static_cast<TintaMermaidShape>(layout->diagram.nodes[index].shape);
}

bool tinta_mermaid_node_has_fill(const TintaMermaidLayout* layout, size_t index, uint32_t* out_rgb) {
    if (!layout || index >= layout->diagram.nodes.size()) return false;
    const auto& s = layout->diagram.nodes[index].style;
    if (!s.hasFill) return false;
    if (out_rgb) *out_rgb = s.fill.rgb;
    return true;
}

bool tinta_mermaid_node_has_stroke(const TintaMermaidLayout* layout, size_t index, uint32_t* out_rgb) {
    if (!layout || index >= layout->diagram.nodes.size()) return false;
    const auto& s = layout->diagram.nodes[index].style;
    if (!s.hasStroke) return false;
    if (out_rgb) *out_rgb = s.stroke.rgb;
    return true;
}

size_t tinta_mermaid_group_count(const TintaMermaidLayout* layout) {
    return layout ? layout->placement.groups.size() : 0;
}

bool tinta_mermaid_group_rect(const TintaMermaidLayout* layout, size_t index,
                              float* x, float* y, float* w, float* h) {
    if (!layout || index >= layout->placement.groups.size()) return false;
    const auto& r = layout->placement.groups[index];
    if (mermaid::isEmpty(r)) return false;
    if (x) *x = r.left;
    if (y) *y = r.top;
    if (w) *w = r.right - r.left;
    if (h) *h = r.bottom - r.top;
    return true;
}

const char* tinta_mermaid_group_label(const TintaMermaidLayout* layout, size_t index) {
    if (!layout || index >= layout->diagram.subgraphs.size()) return "";
    return layout->diagram.subgraphs[index].label.c_str();
}

size_t tinta_mermaid_edge_count(const TintaMermaidLayout* layout) {
    return layout ? layout->placement.edges.size() : 0;
}

size_t tinta_mermaid_edge_point_count(const TintaMermaidLayout* layout, size_t edge_index) {
    if (!layout || edge_index >= layout->placement.edges.size()) return 0;
    return layout->placement.edges[edge_index].points.size();
}

TintaMermaidPoint tinta_mermaid_edge_point(const TintaMermaidLayout* layout, size_t edge_index, size_t pt_index) {
    if (!layout || edge_index >= layout->placement.edges.size()) return {0.0f, 0.0f};
    const auto& pts = layout->placement.edges[edge_index].points;
    if (pt_index >= pts.size()) return {0.0f, 0.0f};
    return {pts[pt_index].x, pts[pt_index].y};
}

bool tinta_mermaid_edge_directed(const TintaMermaidLayout* layout, size_t edge_index) {
    if (!layout || edge_index >= layout->diagram.edges.size()) return true;
    return layout->diagram.edges[edge_index].directed;
}

bool tinta_mermaid_edge_dashed(const TintaMermaidLayout* layout, size_t edge_index) {
    if (!layout || edge_index >= layout->diagram.edges.size()) return false;
    return layout->diagram.edges[edge_index].dashed;
}

bool tinta_mermaid_edge_has_label(const TintaMermaidLayout* layout, size_t edge_index,
                                  float* x, float* y, float* w, float* h) {
    if (!layout || edge_index >= layout->placement.edges.size()) return false;
    const auto& er = layout->placement.edges[edge_index];
    if (!er.hasLabel) return false;
    if (x) *x = er.label.left;
    if (y) *y = er.label.top;
    if (w) *w = er.label.right - er.label.left;
    if (h) *h = er.label.bottom - er.label.top;
    return true;
}

const char* tinta_mermaid_edge_label(const TintaMermaidLayout* layout, size_t edge_index) {
    if (!layout || edge_index >= layout->diagram.edges.size()) return "";
    return layout->diagram.edges[edge_index].label.c_str();
}

// ============================================================================
// LaTeX Math Bridge (UTF-8 <-> UTF-32 wstring)
// ============================================================================

static std::wstring utf8_to_wstring(const char* s, size_t len) {
    std::wstring out;
    if (!s || len == 0) return out;
    out.reserve(len);
    size_t i = 0;
    while (i < len) {
        uint8_t c = static_cast<uint8_t>(s[i]);
        uint32_t cp = 0;
        if (c < 0x80) {
            cp = c;
            i += 1;
        } else if ((c & 0xE0) == 0xC0 && i + 1 < len) {
            cp = ((c & 0x1F) << 6) | (static_cast<uint8_t>(s[i + 1]) & 0x3F);
            i += 2;
        } else if ((c & 0xF0) == 0xE0 && i + 2 < len) {
            cp = ((c & 0x0F) << 12) |
                 ((static_cast<uint8_t>(s[i + 1]) & 0x3F) << 6) |
                 (static_cast<uint8_t>(s[i + 2]) & 0x3F);
            i += 3;
        } else if ((c & 0xF8) == 0xF0 && i + 3 < len) {
            cp = ((c & 0x07) << 18) |
                 ((static_cast<uint8_t>(s[i + 1]) & 0x3F) << 12) |
                 ((static_cast<uint8_t>(s[i + 2]) & 0x3F) << 6) |
                 (static_cast<uint8_t>(s[i + 3]) & 0x3F);
            i += 4;
        } else {
            cp = 0xFFFD;
            i += 1;
        }
        out.push_back(static_cast<wchar_t>(cp));
    }
    return out;
}

static std::string wstring_to_utf8(const std::wstring& ws) {
    std::string out;
    out.reserve(ws.size());
    for (wchar_t wc : ws) {
        uint32_t cp = static_cast<uint32_t>(wc);
        if (cp < 0x80) {
            out.push_back(static_cast<char>(cp));
        } else if (cp < 0x800) {
            out.push_back(static_cast<char>(0xC0 | (cp >> 6)));
            out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
        } else if (cp < 0x10000) {
            out.push_back(static_cast<char>(0xE0 | (cp >> 12)));
            out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
            out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
        } else {
            out.push_back(static_cast<char>(0xF0 | (cp >> 18)));
            out.push_back(static_cast<char>(0x80 | ((cp >> 12) & 0x3F)));
            out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
            out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
        }
    }
    return out;
}

struct TintaMathNode {
    TintaMathKind kind = TINTA_MATH_ROW;
    std::string text;
    uint32_t open_delim = 0;
    uint32_t close_delim = 0;
    int deco_kind = 0;
    bool roman = false;
    bool bold = false;
    bool large_op = false;
    bool limit_op = false;
    bool no_bar = false;
    float space = 0.0f;
    std::vector<std::unique_ptr<TintaMathNode>> kids;
    std::vector<std::vector<std::unique_ptr<TintaMathNode>>> cells;
};

struct TintaMathDoc {
    std::unique_ptr<TintaMathNode> root;
};

static std::unique_ptr<TintaMathNode> convert_math_node(const tinta_math::MNodePtr& src) {
    if (!src) return nullptr;
    auto node = std::make_unique<TintaMathNode>();
    node->kind = static_cast<TintaMathKind>(src->kind);
    node->text = wstring_to_utf8(src->text);
    node->open_delim = static_cast<uint32_t>(src->open);
    node->close_delim = static_cast<uint32_t>(src->close);
    node->deco_kind = src->decoKind;
    node->roman = src->roman;
    node->bold = src->bold;
    node->large_op = src->largeOp;
    node->limit_op = src->limitOp;
    node->no_bar = src->noBar;
    node->space = src->space;

    node->kids.reserve(src->kids.size());
    for (const auto& k : src->kids) {
        node->kids.push_back(convert_math_node(k));
    }

    node->cells.reserve(src->cells.size());
    for (const auto& row : src->cells) {
        std::vector<std::unique_ptr<TintaMathNode>> outRow;
        outRow.reserve(row.size());
        for (const auto& cell : row) {
            outRow.push_back(convert_math_node(cell));
        }
        node->cells.push_back(std::move(outRow));
    }
    return node;
}

TintaMathDoc* tinta_math_parse(const char* utf8, size_t len) {
    auto* doc = new TintaMathDoc();
    std::wstring w = utf8_to_wstring(utf8, len);
    auto mroot = tinta_math::parseLatex(w);
    doc->root = convert_math_node(mroot);
    return doc;
}

void tinta_math_free(TintaMathDoc* doc) {
    delete doc;
}

const TintaMathNode* tinta_math_root(const TintaMathDoc* doc) {
    return doc ? doc->root.get() : nullptr;
}

TintaMathKind tinta_math_node_kind(const TintaMathNode* node) {
    return node ? node->kind : TINTA_MATH_ROW;
}

const char* tinta_math_node_text(const TintaMathNode* node) {
    return node ? node->text.c_str() : "";
}

uint32_t tinta_math_node_open_delim(const TintaMathNode* node) {
    return node ? node->open_delim : 0;
}

uint32_t tinta_math_node_close_delim(const TintaMathNode* node) {
    return node ? node->close_delim : 0;
}

int tinta_math_node_deco_kind(const TintaMathNode* node) {
    return node ? node->deco_kind : 0;
}

bool tinta_math_node_roman(const TintaMathNode* node) {
    return node ? node->roman : false;
}

bool tinta_math_node_bold(const TintaMathNode* node) {
    return node ? node->bold : false;
}

bool tinta_math_node_large_op(const TintaMathNode* node) {
    return node ? node->large_op : false;
}

bool tinta_math_node_limit_op(const TintaMathNode* node) {
    return node ? node->limit_op : false;
}

bool tinta_math_node_no_bar(const TintaMathNode* node) {
    return node ? node->no_bar : false;
}

float tinta_math_node_space(const TintaMathNode* node) {
    return node ? node->space : 0.0f;
}

size_t tinta_math_node_kid_count(const TintaMathNode* node) {
    return node ? node->kids.size() : 0;
}

const TintaMathNode* tinta_math_node_kid_at(const TintaMathNode* node, size_t index) {
    if (!node || index >= node->kids.size()) return nullptr;
    return node->kids[index].get();
}

size_t tinta_math_node_grid_row_count(const TintaMathNode* node) {
    return node ? node->cells.size() : 0;
}

size_t tinta_math_node_grid_col_count(const TintaMathNode* node, size_t row) {
    if (!node || row >= node->cells.size()) return 0;
    return node->cells[row].size();
}

const TintaMathNode* tinta_math_node_grid_cell(const TintaMathNode* node, size_t row, size_t col) {
    if (!node || row >= node->cells.size() || col >= node->cells[row].size()) return nullptr;
    return node->cells[row][col].get();
}

} // extern "C"
