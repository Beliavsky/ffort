program p
implicit none
integer :: v,w
call wrapper(9,v)
call read_array(w)
print *,v,w
end program
subroutine wrapper(x,y)
implicit none
integer,intent(in) :: x
integer,intent(out) :: y
integer :: residue
y=residue(x,4)
end subroutine
integer function residue(x,n)
implicit none
integer,intent(in) :: x,n
residue=modulo(x,n)
end function
subroutine read_array(value)
implicit none
integer,intent(out) :: value
integer :: residue(2)
residue=[11,12]
value=residue(2)
end subroutine
