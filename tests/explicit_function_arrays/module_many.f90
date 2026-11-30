module matrix_inputs
implicit none
contains
logical function many(n, &
    i1,i2,i3,j1,j2,j3, &
    r1,r2,r3,s1,s2,s3, &
    l1,l2,l3,c1,c2,c3, &
    z1,z2,z3,t1,t2,t3) result(ok)
implicit none
integer, intent(in) :: n
integer :: i1(0:n-1)
integer :: i2(0:n-1,1:n)
integer :: i3(0:n-1,1:n,-2:n-3)
integer(8) :: j1(0:n-1)
integer(8) :: j2(0:n-1,1:n)
integer(8) :: j3(0:n-1,1:n,-2:n-3)
real :: r1(0:n-1)
real :: r2(0:n-1,1:n)
real :: r3(0:n-1,1:n,-2:n-3)
real(8) :: s1(0:n-1)
real(8) :: s2(0:n-1,1:n)
real(8) :: s3(0:n-1,1:n,-2:n-3)
logical :: l1(0:n-1)
logical :: l2(0:n-1,1:n)
logical :: l3(0:n-1,1:n,-2:n-3)
complex :: c1(0:n-1)
complex :: c2(0:n-1,1:n)
complex :: c3(0:n-1,1:n,-2:n-3)
complex(8) :: z1(0:n-1)
complex(8) :: z2(0:n-1,1:n)
complex(8) :: z3(0:n-1,1:n,-2:n-3)
character(3) :: t1(0:n-1)
character(3) :: t2(0:n-1,1:n)
character(3) :: t3(0:n-1,1:n,-2:n-3)
ok = .true.
ok = ok .and. (i1(1) == 7)
ok = ok .and. (i2(1,2) == 7)
ok = ok .and. (i3(1,2,-1) == 7)
ok = ok .and. (j1(1) == 9007199254740993_8)
ok = ok .and. (j2(1,2) == 9007199254740993_8)
ok = ok .and. (j3(1,2,-1) == 9007199254740993_8)
ok = ok .and. (r1(1) == 2.5)
ok = ok .and. (r2(1,2) == 2.5)
ok = ok .and. (r3(1,2,-1) == 2.5)
ok = ok .and. (s1(1) == 0.25d0)
ok = ok .and. (s2(1,2) == 0.25d0)
ok = ok .and. (s3(1,2,-1) == 0.25d0)
ok = ok .and. l1(1)
ok = ok .and. l2(1,2)
ok = ok .and. l3(1,2,-1)
ok = ok .and. (c1(1) == (1.0,3.0))
ok = ok .and. (c2(1,2) == (1.0,3.0))
ok = ok .and. (c3(1,2,-1) == (1.0,3.0))
ok = ok .and. (z1(1) == (3.0d0,5.0d0))
ok = ok .and. (z2(1,2) == (3.0d0,5.0d0))
ok = ok .and. (z3(1,2,-1) == (3.0d0,5.0d0))
ok = ok .and. (t1(1) == 'abc')
ok = ok .and. (t2(1,2) == 'abc')
ok = ok .and. (t3(1,2,-1) == 'abc')
end function many
end module matrix_inputs
program test
use matrix_inputs
implicit none
integer :: i1(3)
integer :: i2(3,3)
integer :: i3(3,3,3)
integer(8) :: j1(3)
integer(8) :: j2(3,3)
integer(8) :: j3(3,3,3)
real :: r1(3)
real :: r2(3,3)
real :: r3(3,3,3)
real(8) :: s1(3)
real(8) :: s2(3,3)
real(8) :: s3(3,3,3)
logical :: l1(3)
logical :: l2(3,3)
logical :: l3(3,3,3)
complex :: c1(3)
complex :: c2(3,3)
complex :: c3(3,3,3)
complex(8) :: z1(3)
complex(8) :: z2(3,3)
complex(8) :: z3(3,3,3)
character(3) :: t1(3)
character(3) :: t2(3,3)
character(3) :: t3(3,3,3)
i1 = 7
i2 = 7
i3 = 7
i3 = -1
i3(2,3,1)=7
j1 = 9007199254740993_8
j2 = 9007199254740993_8
j3 = 9007199254740993_8
r1 = 2.5
r2 = 2.5
r3 = 2.5
s1 = 0.25d0
s2 = 0.25d0
s3 = 0.25d0
l1 = .true.
l2 = .true.
l3 = .true.
c1 = (1.0,3.0)
c2 = (1.0,3.0)
c3 = (1.0,3.0)
z1 = (3.0d0,5.0d0)
z2 = (3.0d0,5.0d0)
z3 = (3.0d0,5.0d0)
t1 = 'abc'
t2 = 'abc'
t3 = 'abc'
if (.not. many(2, &
    i1,i2,i3,j1,j2,j3, &
    r1,r2,r3,s1,s2,s3, &
    l1,l2,l3,c1,c2,c3, &
    z1,z2,z3,t1,t2,t3)) stop 1
print *, 'many ok'
end program test
