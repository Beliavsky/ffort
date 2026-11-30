module m_text
  implicit none
contains
  character(8) function glue(t)
    character(2) :: t(3)
    glue = t(1)//'|'//t(2)//'|'//t(3)
  end function
end module
program test
  use m_text
  implicit none
  character(3) :: t(2)
  t = ['abc','def']
  if (glue(t)/='ab|cd|ef') stop 1
  print *, 'character units ok'
end program
