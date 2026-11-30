! SPDX-License-Identifier: MIT
! Host stdin is available only through an explicitly attached CLI/REPL callback.
module fi_standard_input
 use, intrinsic::iso_fortran_env,only:input_unit,output_unit,iostat_end,iostat_eor
 implicit none
 private
 public::read_standard_input_record,reset_standard_input_adapter,standard_input_unusable,standard_input_at_end
 logical,save::at_end=.false.,unusable=.false.
 integer,save::consumed=0
 integer,parameter::session_cap=4194304
contains
 subroutine reset_standard_input_adapter()
  at_end=.false.;unusable=.false.;consumed=0
 end subroutine
 logical function standard_input_at_end()
  standard_input_at_end=at_end
 end function
 logical function standard_input_unusable()
  standard_input_unusable=unusable
 end function
 subroutine read_standard_input_record(record,length,status)
  character(65536),intent(out)::record
  integer,intent(out)::length,status
  character::extra
  integer::ios,n,capacity
  record='';length=0;status=1
  if(unusable)return
  if(at_end)then
   status=-1;return
  endif
  flush(output_unit,iostat=ios)
  if(ios/=0)then
   unusable=.true.;return
  endif
  capacity=min(len(record),session_cap-consumed)
  if(capacity<=0)then
   unusable=.true.;return
  endif
  read(input_unit,'(a)',advance='no',size=length,iostat=ios)record(:capacity)
  consumed=consumed+length
  if(ios==iostat_eor)then
   status=0;return
  endif
  if(ios==iostat_end)then
   at_end=.true.;status=-1
   if(length>0)status=0
   return
  endif
  if(ios/=0)then
   unusable=.true.;length=0;return
  endif
  if(consumed>=session_cap)then
   unusable=.true.;length=0;return
  endif
  ! A full buffer may end exactly at EOR. Probe without losing the next record.
  read(input_unit,'(a)',advance='no',size=n,iostat=ios)extra
  consumed=consumed+n
  if(ios==iostat_eor.and.n==0)then
   status=0;return
  endif
  if(ios==iostat_end.and.n==0)then
   at_end=.true.;status=0;return
  endif
  ! An oversized or failed record cannot safely be retried as REPL source.
  ! Poison the adapter after the bounded buffer/probe; never drain unbounded
  ! host input, and never reinterpret its remaining bytes as source commands.
  length=0;record='';status=1;unusable=.true.
  if(ios==iostat_end)at_end=.true.
 end subroutine
end module
