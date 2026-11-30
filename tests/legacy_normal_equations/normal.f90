subroutine scale(n,a,c,flag)
 implicit none
 integer,intent(in):: n
 real(8),intent(in):: a(n,n)
 real(8),intent(out):: c(n,n)
 integer,intent(out):: flag
 c=a
 flag=0
end subroutine
subroutine send(n,a,y,x)
 implicit none
 integer,intent(in):: n
 real(8),intent(in):: a(n,n),y(n)
 real(8),intent(out):: x(n)
 x=matmul(a,y)
end subroutine
module normal_mod
implicit none
contains
subroutine solve_local(m,n,a,b,x,flag)
 integer :: m,n
 real(8) :: a(m,n),b(m),x(n),ata(n,n),fac(n,n),atb(n)
 integer :: flag
 flag=0
 if(m<n)then
   flag=1
   return
 end if
 ata(1:n,1:n)=matmul(transpose(a(1:m,1:n)),a(1:m,1:n))
 atb(1:n)=matmul(transpose(a(1:m,1:n)),b(1:m))
 call scale(n,ata,fac,flag)
 if(flag/=0)return
 call send(n,fac,atb,x)
end subroutine
end module
program main
 use normal_mod
 implicit none
 real(8) :: a(3,2), b(3),x(2)
 integer :: flag
 a=reshape([1d0,0d0,0d0,0d0,2d0,0d0],shape(a))
 b=[4d0,3d0,2d0]
 call solve_local(3,2,a,b,x,flag)
 write(*,'(i0,2f8.2)') flag,x
end program
