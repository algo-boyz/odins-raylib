package ufbx_assets

import "base:runtime"
import "core:fmt"
import "core:math"
import la "core:math/linalg"
import "core:time"

import rl "vendor:raylib"

import fbx "./ufbx"

load_mesh :: proc() -> (indices: []u32, positions: [][3]f32, normals: [][3]f32, uvs: [][2]f32) {
    // Load the .fbx file
    opts := fbx.Load_Opts{}
    err := fbx.Error{}
    scene := fbx.load_file("assets/suzanne.fbx", &opts, &err)
    if scene == nil {
        fmt.printf("%s\n", err.description.data)
        panic("Failed to load")
    }
    // Retrieve the first mesh
    mesh: ^fbx.Mesh
    for i in 0 ..< scene.nodes.count {
        node := scene.nodes.data[i]
        if node.is_root || node.mesh == nil { continue }
        mesh = node.mesh
        break
    }

    // Unpack / triangulate the index data
    index_count := 3 * mesh.num_triangles
    indices = make([]u32, index_count)
    off := u32(0)
    for i in 0 ..< mesh.faces.count {
        face := mesh.faces.data[i]
        tris := fbx.catch_triangulate_face(nil, &indices[off], uint(index_count), mesh, face)
        off += 3 * tris
    }

    // Unpack the vertex data
    vertex_count := mesh.num_indices
    positions = make([][3]f32, vertex_count)
    normals = make([][3]f32, vertex_count)
    uvs = make([][2]f32, vertex_count)

    for i in 0..< vertex_count {
        pos := mesh.vertex_position.values.data[mesh.vertex_position.indices.data[i]]
        norm := mesh.vertex_normal.values.data[mesh.vertex_normal.indices.data[i]]
        uv := mesh.vertex_uv.values.data[mesh.vertex_uv.indices.data[i]]
        positions[i] = {f32(pos.x), f32(pos.y), f32(pos.z)}
        normals[i] = {f32(norm.x), f32(norm.y), f32(norm.z)}
        uvs[i] = {f32(uv.x), f32(uv.y)}
    }

    // Free the fbx data
    fbx.free_scene(scene)

    return
}

WIDTH :: 1200
HEIGHT :: 920

main :: proc() {
    fmt.println("Loading mesh...")
    // Load mesh data from the fbx
    indices, positions, normals, uvs := load_mesh()
    defer delete(indices)
    defer delete(positions)
    defer delete(normals)
    defer delete(uvs)

    if len(positions) > 65535 {
        panic("Mesh has too many vertices for 16-bit indices")
    }

    // Init Raylib first: every GPU resource (shaders, meshes, textures)
    // needs a live OpenGL context.
    rl.InitWindow(WIDTH, HEIGHT, "odin-ufbx")
    defer rl.CloseWindow()
    rl.SetTargetFPS(60)

    // Raylib frees mesh arrays with its own allocator in UnloadModel,
    // so the buffers must come from rl.MemAlloc, not Odin's `make`.
    mesh := rl.Mesh{}
    mesh.vertexCount = i32(len(positions))
    mesh.triangleCount = i32(len(indices)) / 3
    mesh.vertices  = cast([^]f32)rl.MemAlloc(u32(len(positions) * 3 * size_of(f32)))
    mesh.normals   = cast([^]f32)rl.MemAlloc(u32(len(normals) * 3 * size_of(f32)))
    mesh.texcoords = cast([^]f32)rl.MemAlloc(u32(len(uvs) * 2 * size_of(f32)))
    mesh.indices   = cast([^]u16)rl.MemAlloc(u32(len(indices) * size_of(u16)))

    for p, i in positions {
        mesh.vertices[i * 3 + 0] = p.x
        mesh.vertices[i * 3 + 1] = p.y
        mesh.vertices[i * 3 + 2] = p.z
    }
    for n, i in normals {
        mesh.normals[i * 3 + 0] = n.x
        mesh.normals[i * 3 + 1] = n.y
        mesh.normals[i * 3 + 2] = n.z
    }
    for uv, i in uvs {
        mesh.texcoords[i * 2 + 0] = uv.x
        mesh.texcoords[i * 2 + 1] = uv.y
    }
    for idx, i in indices {
        mesh.indices[i] = u16(idx)
    }

    // LoadModelFromMesh does NOT upload to the GPU; without this the VAO id stays 0
    // and nothing is drawn.
    rl.UploadMesh(&mesh, false)

    model := rl.LoadModelFromMesh(mesh)
    defer rl.UnloadModel(model) // also frees the mesh buffers allocated above

    // Normal-colour shader, applied to the model's material
    shader := rl.LoadShader("assets/shader.vert", "assets/shader.frag")
    defer rl.UnloadShader(shader) // UnloadModel does not unload material shaders
    model.materials[0].shader = shader

    // Setup camera
    camera := rl.Camera3D{
        position = {3, 0, 3},
        target = {0, 0, 0},
        up = {0, 1, 0},
        fovy = 45,
        projection = .PERSPECTIVE,
    }

    sw: time.Stopwatch
    time.stopwatch_start(&sw)

    // Main game loop
    for !rl.WindowShouldClose() {
        t := time.duration_seconds(time.stopwatch_duration(sw))

        // Orbit the camera around the model
        camera.position.x = 3.0 * math.sin(f32(t))
        camera.position.z = 3.0 * math.cos(f32(t))

        rl.BeginDrawing()
            rl.ClearBackground(rl.BLACK)
            rl.BeginMode3D(camera)
                rl.DrawModelEx(model, {0, 0, 0}, {1, 0, 0}, -90, {1, 1, 1}, rl.WHITE)
            rl.EndMode3D()
            rl.DrawFPS(10, 10)
        rl.EndDrawing()
    }
}
