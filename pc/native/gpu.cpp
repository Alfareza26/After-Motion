// Copyright (c) 2024 The AbsentMotion Authors
// Use of this source code is governed by a BSD-style license found in LICENSE.

#define WIN32_LEAN_AND_MEAN
#define NOMINMAX

#include "gpu.h"

#include <cstdlib>
#include <cstring>
#include <memory>
#include <string>

#include "include/core/SkRefCnt.h"
#include "include/gpu/ganesh/GrDirectContext.h"

// Forward declarations for backend implementations
std::unique_ptr<DesktopGpu> CreateDesktopGpuD3D12();
std::unique_ptr<DesktopGpu> CreateDesktopGpuWGL();

// Factory function - creates D3D12 backend first, falls back to WGL
std::unique_ptr<DesktopGpu> CreateDesktopGpu() {
    // Try D3D12 first (primary)
    auto gpu = CreateDesktopGpuD3D12();
    if (gpu) return gpu;

    // Fall back to WGL
    return CreateDesktopGpuWGL();
}