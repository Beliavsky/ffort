! SPDX-License-Identifier: MIT
program test_record_column_pack_membership_guards
    use, intrinsic :: iso_fortran_env, only: int64
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source= &
        'module column_pack_m'//nl// &
        '  implicit none'//nl// &
        '  type :: cell'//nl// &
        '    integer :: key'//nl// &
        '    integer :: spare'//nl// &
        '  end type'//nl// &
        '  interface operator(.in.)'//nl// &
        '    module procedure in_cells'//nl// &
        '  end interface'//nl// &
        'contains'//nl// &
        '  pure logical function in_cells(key,bank) result(tf)'//nl// &
        '    type(cell), intent(in) :: key,bank(:)'//nl// &
        '    integer :: i'//nl// &
        '    tf=.false.'//nl// &
        '    do i=1,size(bank)'//nl// &
        '      if (key%key==bank(i)%key) tf=.true.'//nl// &
        '    end do'//nl// &
        '  end function'//nl// &
        '  pure function columns(vec,mat,good) result(icol)'//nl// &
        '    type(cell), intent(in) :: vec(:), mat(:,:)'//nl// &
        '    logical,intent(in),optional :: good(:,:)'//nl// &
        '    integer :: icol(size(vec))'//nl// &
        '    integer :: i,j,k,ncol'//nl// &
        '    logical :: good_(size(mat,1),size(mat,2))'//nl// &
        '    ncol=size(mat,2)'//nl// &
        '    if (present(good)) then'//nl// &
        '      good_=good'//nl// &
        '    else'//nl// &
        '      good_=.true.'//nl// &
        '    end if'//nl// &
        '    icol=0'//nl// &
        '    do i=1,size(vec)'//nl// &
        '      do j=1,ncol'//nl// &
        '        k=j'//nl// &
        '        if (vec(i) .in. pack(mat(:,k),good_(:,k))) then'//nl// &
        '          icol(i)=k'//nl// &
        '          exit'//nl// &
        '        end if'//nl// &
        '      end do'//nl// &
        '    end do'//nl// &
        '  end function'//nl// &
        'end module'//nl// &
        'program p'//nl// &
        '  use column_pack_m,only:cell,columns'//nl// &
        '  implicit none'//nl// &
        '  type(cell),allocatable :: mat(:,:),vec(:),zero(:,:)'//nl// &
        '  logical,allocatable :: good(:,:)'//nl// &
        '  allocate(mat(6:8,-3:-2),vec(-1:0),good(6:8,-3:-2),zero(0,2))'//nl// &
        '  vec(-1)%key=3'//nl// &
        '  vec(0)%key=8'//nl// &
        '  mat(6,-3)%key=3'//nl// &
        '  mat(7,-3)%key=3'//nl// &
        '  mat(8,-3)%key=7'//nl// &
        '  mat(6,-2)%key=8'//nl// &
        '  mat(7,-2)%key=3'//nl// &
        '  mat(8,-2)%key=4'//nl// &
        '  good=.false.'//nl// &
        '  good(7,-2)=.true.'//nl// &
        '  print *, columns(vec,mat,good)'//nl// &
        '  print *, columns(vec,mat)'//nl// &
        '  print *, columns(vec,zero)'//nl// &
        'end program'//nl
    type(program_t)::good,bad
    type(diagnostic_t)::d
    integer::r,j,checks,a,b
    j=0;checks=0
    call parse_subset(source,good,d)
    call expect(d%code==0)
    call verify_frontend(source,good,d)
    call expect(d%code==0)
    call execute_program(good,d,max_steps=500000_int64)
    call expect(d%code==0)
    do r=1,good%ne
        if(valid_column_pack_membership(good,r))exit
    end do
    call expect(r<=good%ne)
    a=good%expressions(r)%args(1);b=good%expressions(r)%args(2)

    a=good%expressions(b)%args(1)
    do j=1,5
        bad=good
        select case(j)
        case(1);bad%symbols(good%expressions(a)%symbol)%is_target=.true.
        case(2);bad%expressions(a)%stride=good%expressions(a)%left2
        case(3);bad%expressions(r)%rank=1
        case(4);bad%expressions(good%expressions(a)%left2)%column=good%expressions(good%expressions(a)%left2)%column+1
        case(5);bad%expressions(b)%args(2)=a
        end select
        if(j/=4)call expect(.not.valid_column_pack_membership(bad,r))
        if(j/=4)call expect(.not.valid_record_component_uses(bad))
        d=diagnostic_t();call verify_frontend(source,bad,d)
        call expect(d%code/=0)
    end do
    print '(a,i0)','PASS: record column PACK membership assertions: ',checks
contains
    subroutine expect(ok)
        logical,intent(in)::ok
        if(ok)then
            checks=checks+1
            return
        end if
        print *,j,checks
        if(allocated(d%message))print *,d%message
        error stop 1
    end subroutine
end program
