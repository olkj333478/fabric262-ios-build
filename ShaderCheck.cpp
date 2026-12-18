// Feed the production translator real 26.2 sources, then compile and link on ES 3.0.
#include <EGL/egl.h>
#include <GLES3/gl3.h>
#include <glslang/Public/ShaderLang.h>
#if __has_include(<glslang/SPIRV/GlslangToSpv.h>)
#include <glslang/SPIRV/GlslangToSpv.h>
#else
#include <SPIRV/GlslangToSpv.h>
#endif
#include <spirv_cross/spirv_cross_c.h>
#include <algorithm>
#include <cassert>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <map>
#include <regex>
#include <set>
#include <sstream>
#include <vector>

// The device wrapper supplies these values. Always exercise the cold-cache path.
#define GL_COMPUTE_SHADER 0x91B9
#define GL_TESS_CONTROL_SHADER 0x8E88
#define GL_TESS_EVALUATION_SHADER 0x8E87
#define GL_GEOMETRY_SHADER 0x8DD9
#define LOG_D(s,...) if (strstr(s,"ERROR")) fprintf(stderr,s,##__VA_ARGS__);
#define LOG_E(...) fprintf(stderr,__VA_ARGS__);
#define MAJOR 1
#define MINOR 3
#define REVISION 0
#define PATCH 0
struct { bool emulate_texture_buffer = true; } features, *hardware = &features;
struct { bool GL_EXT_texture_query_lod = false; } g_gles_caps;
struct Cache {
    static Cache& get_instance() { static Cache c; return c; }
    const char* get(const char*) { return nullptr; }
    void put(const char*, const char*) {}
};
std::string GLSLtoGLSLES_2(const char*, GLenum, uint, int&);
#include "converter.inc"
#undef str
#undef xstr

namespace fs = std::filesystem;
static fs::path root;
static std::string expand(const fs::path &path, std::set<fs::path> &seen) {
    if (!seen.insert(path).second) return {};
    std::ifstream input(path);
    assert(input.is_open());
    std::string line, result;
    static const std::regex include(R"(#moj_import <minecraft:([a-z0-9_]+\.glsl)>\s*)");
    while (std::getline(input, line)) {
        std::smatch m;
        if (std::regex_match(line, m, include)) result += expand(root / "include" / m[1].str(), seen);
        else if (line.rfind("#version", 0) != 0) result += line + "\n";
        else assert(line.find("330") != std::string::npos);
    }
    return result;
}

static GLuint compile(const fs::path &path, const std::string &defines) {
    std::set<fs::path> seen;
    auto src = "#version 330\n" + defines + "#line 1 0\n" + expand(path, seen);
    GLenum type = path.extension() == ".vsh" ? GL_VERTEX_SHADER : GL_FRAGMENT_SHADER;
    int status = -1;
    auto es = GLSLtoGLSLES(src.c_str(), type, 300, 330, status);
    if (status < 0 || es.rfind("#version 300 es", 0) != 0)
        throw std::runtime_error("Translation failed for " + path.string());
    GLuint shader = glCreateShader(type);
    const char *code = es.c_str();
    glShaderSource(shader, 1, &code, nullptr);
    glCompileShader(shader);
    glGetShaderiv(shader, GL_COMPILE_STATUS, &status);
    if (!status) {
        char log[2048] = {};
        glGetShaderInfoLog(shader, sizeof(log), nullptr, log);
        throw std::runtime_error(path.string() + " " + log);
    }
    return shader;
}

static void link(GLuint vertex, GLuint fragment, const std::string &name) {
    GLuint program = glCreateProgram();
    glAttachShader(program, vertex);
    glAttachShader(program, fragment);
    if (name == "gui") glBindAttribLocation(program, 3, "Position");
    glLinkProgram(program);
    GLint ok = 0;
    glGetProgramiv(program, GL_LINK_STATUS, &ok);
    if (!ok) {
        char log[2048] = {};
        glGetProgramInfoLog(program, sizeof(log), nullptr, log);
        throw std::runtime_error(name + " " + log);
    }
    if (name == "gui") {
        assert(glGetAttribLocation(program, "Position") == 3);
        assert(glGetUniformBlockIndex(program, "Projection") != GL_INVALID_INDEX);
        assert(glGetUniformBlockIndex(program, "DynamicTransforms") != GL_INVALID_INDEX);
    }
    glDeleteProgram(program);
}

int main(int argc, char **argv) {
    assert(argc == 2);
    root = argv[1];
    EGLDisplay display = eglGetDisplay(EGL_DEFAULT_DISPLAY);
    assert(eglInitialize(display, nullptr, nullptr));
    EGLint attrs[] = { EGL_CONTEXT_CLIENT_VERSION, 3, EGL_NONE };
    auto ctx = eglCreateContext(display, nullptr, EGL_NO_CONTEXT, attrs);
    assert(ctx && eglMakeCurrent(display, EGL_NO_SURFACE, EGL_NO_SURFACE, ctx));
    std::cout << glGetString(GL_VERSION) << std::endl;
    std::map<std::string, GLuint> shaders;
    std::map<std::string, std::string> vertices = {
        {"animate_sprite_blit", "animate_sprite"}, {"animate_sprite_interpolate", "animate_sprite"},
        {"spiderclip", "rotscale"}
    };
    const std::string base = "#define PORTAL_LAYERS 15\n";
    for (auto dir : {"core", "post"}) {
        for (auto &entry : fs::directory_iterator(root / dir)) {
            const auto &p = entry.path();
            if (p.extension() == ".vsh" || p.extension() == ".fsh")
                shaders[p.filename().string()] = compile(p, base);
        }
    }
    unsigned pairs = 0;
    for (auto &[key, id] : shaders) {
        if (fs::path(key).extension() != ".fsh") continue;
        auto name = fs::path(key).stem().string();
        auto v = vertices.count(name) ? vertices.at(name) : name;
        if (!shaders.count(v + ".vsh")) v = "screenquad";
        link(shaders.at(v + ".vsh"), id, name);
        pairs++;
    }
    link(shaders.at("debug_point.vsh"), shaders.at("position_color.fsh"), "debug_point");
    pairs++;
    assert(shaders.size() == 71 && pairs == 41);
    for (auto &[key, id] : shaders) glDeleteShader(id);
    std::vector<std::pair<std::string, std::string>> variants = {
        {"text", "IS_GUI\n#define IS_GRAYSCALE"}, {"text", "IS_SEE_THROUGH"},
        {"text_background", "IS_SEE_THROUGH"}, {"entity", "PER_FACE_LIGHTING\n#define DISSOLVE"},
        {"entity", "APPLY_TEXTURE_MATRIX\n#define EMISSIVE\n#define NO_OVERLAY"},
        {"entity", "NO_CARDINAL_LIGHTING\n#define ALPHA_CUTOUT 0.1"},
        {"item", "ALPHA_CUTOUT 0.1"}, {"block", "ALPHA_CUTOUT 0.1"}, {"terrain", "ALPHA_CUTOUT 0.1"}
    };
    for (auto &[name, defines] : variants) {
        auto defs = base + "#define " + defines + "\n";
        auto v = compile(root / "core" / (name + ".vsh"), defs);
        auto f = compile(root / "core" / (name + ".fsh"), defs);
        link(v, f, name);
        glDeleteShader(v);
        glDeleteShader(f);
    }
    assert(glGetError() == GL_NO_ERROR);
    std::cout << "PASS: " << shaders.size() << " shader stages, " << pairs
              << " programs and " << variants.size() << " variants on ES 3.0\n";
}
