/* SPDX-License-Identifier: MIT */

#undef TRACE_SYSTEM
#define TRACE_SYSTEM nvidia_uvm

#if !defined(_UVM_TRACEPOINT_H) || defined(TRACE_HEADER_MULTI_READ)
#define _UVM_TRACEPOINT_H

#include <linux/tracepoint.h>

DECLARE_EVENT_CLASS(uvm_block_map,

    TP_PROTO(u64 start, u64 bytes, u32 processor_id, u32 resident_id, u32 prot),

    TP_ARGS(start, bytes, processor_id, resident_id, prot),

    TP_STRUCT__entry(
        __field(u64, start)
        __field(u64, bytes)
        __field(u32, processor_id)
        __field(u32, resident_id)
        __field(u32, prot)
    ),

    TP_fast_assign(
        __entry->start = start;
        __entry->bytes = bytes;
        __entry->processor_id = processor_id;
        __entry->resident_id = resident_id;
        __entry->prot = prot;
    ),

    TP_printk("start=0x%llx bytes=%llu processor_id=%u resident_id=%u prot=%u",
              __entry->start, __entry->bytes, __entry->processor_id, __entry->resident_id, __entry->prot)
);

DEFINE_EVENT(uvm_block_map, uvm_block_map_cpu_to,
    TP_PROTO(u64 start, u64 bytes, u32 processor_id, u32 resident_id, u32 prot),
    TP_ARGS(start, bytes, processor_id, resident_id, prot)
);

DEFINE_EVENT(uvm_block_map, uvm_block_map_gpu_to,
    TP_PROTO(u64 start, u64 bytes, u32 processor_id, u32 resident_id, u32 prot),
    TP_ARGS(start, bytes, processor_id, resident_id, prot)
);

DECLARE_EVENT_CLASS(uvm_block_unmap,

    TP_PROTO(u64 start, u64 bytes, u32 processor_id),

    TP_ARGS(start, bytes, processor_id),

    TP_STRUCT__entry(
        __field(u64, start)
        __field(u64, bytes)
        __field(u32, processor_id)
    ),

    TP_fast_assign(
        __entry->start = start;
        __entry->bytes = bytes;
        __entry->processor_id = processor_id;
    ),

    TP_printk("start=0x%llx bytes=%llu processor_id=%u",
              __entry->start, __entry->bytes, __entry->processor_id)
);

DEFINE_EVENT(uvm_block_unmap, uvm_block_unmap_cpu,
    TP_PROTO(u64 start, u64 bytes, u32 processor_id),
    TP_ARGS(start, bytes, processor_id)
);

DEFINE_EVENT(uvm_block_unmap, uvm_block_unmap_gpu,
    TP_PROTO(u64 start, u64 bytes, u32 processor_id),
    TP_ARGS(start, bytes, processor_id)
);

#endif

#undef TRACE_INCLUDE_PATH
#define TRACE_INCLUDE_PATH .
#undef TRACE_INCLUDE_FILE
#define TRACE_INCLUDE_FILE uvm_tracepoint
#include <trace/define_trace.h>
