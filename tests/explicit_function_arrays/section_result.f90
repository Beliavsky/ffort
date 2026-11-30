module m_sections
implicit none
contains
  function firsts(a) result(ret)
    integer :: a(2,2)
    integer :: ret(2)
    ret = a(1,:)
  end function firsts
  character(3) function str(a) result(ret)
    character(3), dimension(2) :: a
    ret = a(2)
  end function str
end module m_sections
program checks
  use m_sections
  implicit none
  integer :: a(2,4), ret(2)
  character(3) :: text(3)
  a(:,1)=[1,2]
  a(:,2)=[3,4]
  a(:,3)=[5,6]
  a(:,4)=[7,8]
  text=['foo','bar','baz']
  ret = firsts(a(:,2:4:2))
  if (any(ret /= [3,7])) stop 1
  if (str(text(2:3)) /= 'baz') stop 2
  print *, 'sections ok'
end program checks
