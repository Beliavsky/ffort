! SPDX-License-Identifier: MIT
module fi_version
    implicit none
    private
    public :: interpreter_version, checkpoint_version, fortfront_revision

    ! The checkpoint stamp matches the source ZIP and is compiled into the
    ! executable. It does not depend on the name or location of the binary.
    character(*), parameter :: interpreter_version='0.56.0'
    character(*), parameter :: checkpoint_version='v851'
    character(*), parameter :: fortfront_revision='9a5896a + documented local patches'
end module
