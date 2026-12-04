// Copyright (c) 2024 The AbsentMotion Authors
// Use of this source code is governed by a BSD-style license found in LICENSE.
#pragma once

#define WIN32_LEAN_AND_MEAN
#define NOMINMAX

#include "gpu.h"

#include <cstdlib>
#include <cstring>
#include <memory>
#include <string>

#include "include/core/SkRefCnt.h"
#include "include/gpu/ganesh/GrDirectContext.h"
#include "include/gpu/ganesh/d3d/GrD3DDirectContext.h"
#include "include/gpu/ganesh/d3d/GrD3DBackendContext.h"
#include "include/gpu/ganesh/d3d/GrD3DTypes.h"

#include <dxgi1_4.h>
#include <d3d12.h>
#include <d3dcompiler.h>

#include "src/gpu/ganesh/d3d/GrD3DAMDMemoryAllocator.h"

// D3D12 GPU backend using Skia's Ganesh
struct D3D12Gpu : DesktopGpu {
    D3D12Gpu() : fDevice(nullptr), fQueue(nullptr), fContext(nullptr), fAllocator(nullptr) {}
    ~D3D12Gpu() override { reset(); }

    GrDirectContext* context() override { return fContext.get(); }

    bool init() {
        if (IsSoftwareRender()) return false;

        // Create DXGI factory and enumerate adapters
        gr_cp<IDXGIFactory4> factory;
        HRESULT hr = CreateDXGIFactory1(IID_PPV_ARGS(&factory));
        if (FAILED(hr)) return false;

        // Prefer AMD Radeon adapter (VendorID 0x1002), then other adapters
        gr_cp<IDXGIAdapter1> selectedAdapter;
        for (UINT i = 0; ; ++i) {
            gr_cp<IDXGIAdapter1> adapter;
            if (DXGI_ERROR_NOT_FOUND == factory->EnumAdapters1(i, &adapter)) break;

            DXGI_ADAPTER_DESC1 desc;
            adapter->GetDesc1(&desc);

            // AMD Radeon adapters - prefer these (VendorID 0x1002)
            if (desc.VendorId == 0x1002 && (desc.Flags & DXGI_ADAPTER_FLAG_SOFTWARE) == 0) {
                selectedAdapter = std::move(adapter);
                char str[128];
                WideCharToMultiByte(CP_UTF8, 0, desc.Description, -1, str, sizeof(str), nullptr, nullptr);
                name = "AMD Radeon GPU";
                name += " (" + std::string(str) + ")";
                break;
            }
        }

        // Fallback: any hardware adapter
        if (!selectedAdapter) {
            for (UINT i = 0; ; ++i) {
                gr_cp<IDXGIAdapter1> adapter;
                if (DXGI_ERROR_NOT_FOUND == factory->EnumAdapters1(i, &adapter)) break;

                DXGI_ADAPTER_DESC1 desc;
                adapter->GetDesc1(&desc);
                if ((desc.Flags & DXGI_ADAPTER_FLAG_SOFTWARE) == 0) {
                    selectedAdapter = std::move(adapter);
                    char str[128];
                    WideCharToMultiByte(CP_UTF8, 0, desc.Description, -1, str, sizeof(str), nullptr, nullptr);
                    name = std::string(str);
                    break;
                }
            }
        }

        if (!selectedAdapter) return false;

        // Keep a copy for member storage (gr_cp is move-only but Ganesh retains a reference)
        fAdapter = selectedAdapter;
        fDevice.reset();
        fQueue.reset();
        fAllocator.reset();

        // Create D3D12 device
        hr = D3D12CreateDevice(selectedAdapter.get(), D3D_FEATURE_LEVEL_11_1, IID_PPV_ARGS(&fDevice));
        if (FAILED(hr)) return false;

        // Create command queue
        D3D12_COMMAND_QUEUE_DESC queueDesc = {};
        queueDesc.Type = D3D12_COMMAND_LIST_TYPE_DIRECT;
        queueDesc.Flags = D3D12_COMMAND_QUEUE_FLAG_NONE;
        hr = fDevice->CreateCommandQueue(&queueDesc, IID_PPV_ARGS(&fQueue));
        if (FAILED(hr)) return false;

        // Create D3D12 memory allocator using Skia's AMD allocator wrapper
        fAllocator = GrD3DAMDMemoryAllocator::Make(selectedAdapter.get(), fDevice.get());
        if (!fAllocator) return false;

        // Configure GrD3DBackendContext - copying the smart pointers AddRefs for Ganesh
        GrD3DBackendContext backend;
        backend.fAdapter = fAdapter;
        backend.fDevice = fDevice;
        backend.fQueue = fQueue;
        backend.fMemoryAllocator = fAllocator;
        backend.fProtectedContext = GrProtected::kNo;

        GrContextOptions options;

        fContext = GrDirectContexts::MakeD3D(backend, options);
        return fContext != nullptr;
    }

    void reset() {
        if (fContext) {
            fContext->abandonContext();
            fContext.reset();
        }
        fAllocator.reset();
        fQueue.reset();
        fDevice.reset();
        fAdapter.reset();
    }

private:
    gr_cp<ID3D12Device> fDevice;
    gr_cp<ID3D12CommandQueue> fQueue;
    sk_sp<GrDirectContext> fContext;
    sk_sp<GrD3DMemoryAllocator> fAllocator;
    gr_cp<IDXGIAdapter1> fAdapter;
};

std::unique_ptr<DesktopGpu> CreateDesktopGpuD3D12() {
    auto gpu = std::make_unique<D3D12Gpu>();
    if (!gpu->init()) return nullptr;
    return gpu;
}