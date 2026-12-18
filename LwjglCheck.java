import java.io.*;
import java.lang.classfile.*;
import java.lang.classfile.constantpool.*;
import java.util.*;
import java.util.jar.JarFile;

// Check symbolic references without initializing native code or running the game.
public class LwjglCheck {
    private static final String GLFW = "org/lwjgl/glfw/GLFW";
    private static final ClassFile reader = ClassFile.of();
    private static final Map<String, Set<String>> members = new HashMap<>();

    private static Set<String> api(String owner) throws IOException {
        if (members.containsKey(owner)) return members.get(owner);
        Set<String> result = new HashSet<>();
        members.put(owner, result);
        try (var stream = ClassLoader.getSystemResourceAsStream(owner + ".class")) {
            if (stream == null) return result;
            ClassModel cls = reader.parse(stream.readAllBytes());
            for (MethodModel m : cls.methods()) {
                if (!m.flags().has(java.lang.reflect.AccessFlag.PUBLIC)) continue;
                if (owner.equals(GLFW) && !m.flags().has(java.lang.reflect.AccessFlag.STATIC)) continue;
                result.add(m.methodName().stringValue() + m.methodType().stringValue());
            }
            for (FieldModel f : cls.fields())
                result.add(f.fieldName().stringValue() + f.fieldType().stringValue());
            if (cls.superclass().isPresent()) result.addAll(api(cls.superclass().get().asInternalName()));
            for (var itf : cls.interfaces()) result.addAll(api(itf.asInternalName()));
        }
        return result;
    }

    public static void main(String[] args) throws IOException {
        Set<String> seen = new TreeSet<>();
        Set<String> glfw = new TreeSet<>();
        Set<String> missing = new TreeSet<>();
        try (var jar = new JarFile(args[0])) {
            for (var entry : Collections.list(jar.entries())) {
                if (!entry.getName().endsWith(".class")) continue;
                ClassModel cls;
                try (var in = jar.getInputStream(entry)) {
                    cls = reader.parse(in.readAllBytes());
                }
                for (var item : cls.constantPool()) {
                    if (!(item instanceof MemberRefEntry ref)) continue;
                    String owner = ref.owner().asInternalName();
                    if (!owner.startsWith("org/lwjgl/")) continue;
                    String signature = ref.name().stringValue() + ref.type().stringValue();
                    if (!seen.add(owner + "." + signature)) continue;
                    if (owner.equals(GLFW)) glfw.add(signature);
                    if (!api(owner).contains(signature)) {
                        missing.add(owner + "." + signature + " used by " + cls.thisClass().asInternalName());
                    }
                }
            }
        }
        System.out.println("26.2 references: " + seen.size() + " LWJGL members including " + glfw.size() + " GLFW calls");
        for (String m : missing) System.out.println("Missing: " + m);
        if (!glfw.contains("glfwPlatformSupported(I)Z") || !glfw.contains("glfwInit()Z"))
            throw new AssertionError("Expected 26.2 initialization calls not found");
        if (missing.stream().anyMatch(s -> !s.startsWith("org/lwjgl/vulkan/")))
            throw new AssertionError("Unresolved LWJGL calls outside the experimental Vulkan backend");
        System.out.println("PASS: all direct GLFW calls resolve, including glfwPlatformSupported(I)Z");
    }
}
