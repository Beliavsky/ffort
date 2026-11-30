! SPDX-License-Identifier: MIT
! Build-time input limits shared by the CLI and reusable parser API.
module fi_limits
    implicit none
    private
    public :: max_source_bytes, max_combined_source_bytes, max_tokens, max_combined_tokens
    public :: max_symbols, max_procedures, max_generics, max_access_names, max_only_names
    ! Keep source sizes representable by default INTEGER indices (with headroom).
    integer, parameter :: max_source_bytes=1048576, max_combined_source_bytes=2097152
    ! Both cap counts include the final synthetic statement separator and EOF.
    integer, parameter :: max_tokens=262144, max_combined_tokens=327680
    ! Whole-source metadata limits, independent of active call depth and array storage.
    ! Enlarged metadata storage is allocated on the heap, never embedded on stack.
    integer, parameter :: max_symbols=16384, max_procedures=2048, max_generics=512
    integer, parameter :: max_access_names=1024, max_only_names=1024
end module
