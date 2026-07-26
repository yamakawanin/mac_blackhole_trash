/*
 Derived in part from ghostty-blackhole/blackhole.glsl.
 Copyright (c) 2026 s13k <s13k@pm.me>
 Licensed under the MIT License; see THIRD_PARTY_NOTICES.md.

 The shared ABI lives in SharedTypes.h because Metal translation units require
 a header for declarations shared by independently compiled .metal files.
*/
#include "SharedTypes.h"

vertex RasterData fullScreenVertex(uint vertexID [[vertex_id]]) {
    const float2 positions[3] = {
        float2(-1.0, -1.0), float2(3.0, -1.0), float2(-1.0, 3.0)
    };
    RasterData output;
    output.position = float4(positions[vertexID], 0.0, 1.0);
    output.uv = float2(
        (positions[vertexID].x + 1.0) * 0.5,
        1.0 - (positions[vertexID].y + 1.0) * 0.5
    );
    return output;
}

