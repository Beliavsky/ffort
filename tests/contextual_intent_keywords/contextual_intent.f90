module m_intent_name
  implicit none
contains
  subroutine calc(in,out,inout)
    integer, intent(in) :: in
    integer, intent(out) :: out
    integer, intent(inout) :: inout
    out=in*2
    inout=inout+1
  end subroutine
end module

program test_contextual_intent
  use m_intent_name
  implicit none
  integer :: out,inout
  inout=3
  call calc(in=7,out=out,inout=inout)
  print '(2i6)',out,inout
end program
