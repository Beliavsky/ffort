! SPDX-License-Identifier: MIT
program test_imported_generic_extension_source_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter::nl=new_line('a')
    character(*),parameter::source= &
        'module provider'//nl// &
        '  implicit none'//nl// &
        '  private'//nl// &
        '  public :: adjust'//nl// &
        '  interface adjust'//nl// &
        '    module procedure adjust_i'//nl// &
        '  end interface'//nl// &
        'contains'//nl// &
        '  subroutine adjust_i(n, ans, bonus)'//nl// &
        '    integer, intent(in) :: n'//nl// &
        '    integer, intent(out) :: ans'//nl// &
        '    integer, intent(in), optional :: bonus'//nl// &
        '    ans = n+10'//nl// &
        '    if (present(bonus)) ans = ans+bonus'//nl// &
        '  end subroutine'//nl// &
        'end module'//nl// &
        'module extension'//nl// &
        '  use provider, only: adjust'//nl// &
        '  implicit none'//nl// &
        '  private'//nl// &
        '  public :: adjust, inside'//nl// &
        '  interface adjust'//nl// &
        '    module procedure adjust_r'//nl// &
        '  end interface'//nl// &
        'contains'//nl// &
        '  subroutine adjust_r(x, ans)'//nl// &
        '    real, intent(in) :: x'//nl// &
        '    real, intent(out) :: ans'//nl// &
        '    ans = x+20.0'//nl// &
        '  end subroutine'//nl// &
        '  subroutine inside()'//nl// &
        '    integer :: a'//nl// &
        '    real :: b'//nl// &
        '    call adjust(3, a)'//nl// &
        '    call adjust(x=2.0, ans=b)'//nl// &
        "    write(*,'(i3,1x,f5.1)') a, b"//nl// &
        '  end subroutine'//nl// &
        'end module'//nl// &
        'program main'//nl// &
        '  use extension, only: adjust, inside'//nl// &
        '  implicit none'//nl// &
        '  integer :: a'//nl// &
        '  real :: b'//nl// &
        '  call adjust(n=4, ans=a, bonus=2)'//nl// &
        '  call adjust(5.0, b)'//nl// &
        "  write(*,'(i3,1x,f5.1)') a, b"//nl// &
        '  call inside()'//nl// &
        'end program'
    type(program_t)::p,bad
    type(diagnostic_t)::d
    integer::trial,g,base,use_index,call_pc,i,j
    trial=0
    call parse_subset(source,p,d)
    call expect(d%code==0,'parser merged provider with local interface')
    call verify_frontend(source,p,d)
    call expect(d%code==0,'independent source verifier accepts both scopes')
    call expect(p%ng==2,'provider and extension are separate')
    g=2;base=generic_extension_parent(p,2,'adjust')
    call expect(base==1.and.valid_merged_generic(p,g,1,base),'exact local and imported specific split')
    use_index=0;call_pc=0
    do i=1,p%nu
        if(p%use_scopes(i)==-2.and.p%uses(i)==1)use_index=i
    end do
    do i=1,p%nc
        if(p%code(i)%scope/=0.or.p%code(i)%op/=op_call.or.p%code(i)%generic_id/=g)cycle
        if(p%code(i)%symbol==p%generics(base)%procedures(1))then
            call_pc=i;exit
        end if
    end do
    call expect(min(use_index,call_pc)>0,'find imported provider and main inherited call')
    do trial=1,7
        bad=p
        select case(trial)
        case(1)
            bad%generics(g)%nprocedures=1
        case(2)
            bad%generics(g)%procedures(2)=bad%generics(g)%procedures(1)
        case(3)
            bad%generics(g)%procedure_names(2)='replacement'
        case(4)
            bad%generics(g)%is_public=.false.
        case(5)
            bad%code(call_pc)%generic_id=base
        case(6)
            bad%use_only(use_index)=.false.
            bad%n_only(use_index)=0
        case(7)
            bad%generics(base)%is_public=.false.
        end select
        d=diagnostic_t()
        call verify_frontend(source,bad,d)
        call expect(d%code/=0,'reject invented/dropped origin, specific or visibility')
    end do
    print '(a)','PASS: seven merged generic source guard mutations'
contains
    subroutine expect(ok,description)
        logical,intent(in)::ok
        character(*),intent(in)::description
        if(ok)return
        write(error_unit,'(a,i0,2a)')'case ',trial,': ',description
        if(allocated(d%message))write(error_unit,'(a)')d%message
        stop 1
    end subroutine
end program
