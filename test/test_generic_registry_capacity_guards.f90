program test_generic_registry_capacity_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    character(*),parameter::nl=new_line('a')
    character(:),allocatable::source
    character(*),parameter::tail='contains'//nl//'integer function worker(x) result(y)'//nl// &
        'integer,intent(in)::x'//nl//'y=10+x'//nl//'end function'//nl//'end module'//nl// &
        'program main'//nl//'use inventory, only: g1'//nl//'implicit none'//nl// &
        'print *,g1(1)'//nl//'end program'//nl
    character(10)::number
    type(program_t)::p
    type(diagnostic_t)::d
    integer::j,which
    source='module inventory'//nl//'implicit none'//nl
    do j=1,256
        write(number,'(i0)')j
        source=source//'interface g'//trim(number)//nl//'module procedure worker'//nl//'end interface'//nl
    end do
    call parse_subset(source//tail,p,d)
    if(d%code/=0)error stop '256 declarations did not parse'
    if(size(p%generics)/=256.or.p%ng/=256)error stop 'registry eagerly grew'
    source=source//'interface g257'//nl//'module procedure worker'//nl//'end interface'//nl//tail
    do which=1,4
        call parse_subset(source,p,d)
        if(d%code/=0)error stop '257 declarations did not parse'
        if(size(p%generics)/=512.or.p%ng/=257)error stop 'registry did not grow'
        if(p%generics(1)%name/='g1'.or.p%generics(257)%name/='g257')error stop 'registry integrity'
        select case(which)
        case(2);p%ng=max_generics+1
        case(3);p%generics=p%generics(:256)
        case(4);p%generics(257)%module_id=0
        end select
        call verify_frontend(source,p,d)
        if((d%code==0).neqv.(which==1))then
            print *,which,d%code
            if(allocated(d%message))print *,d%message
            error stop 'registry verifier guard'
        end if
    end do
    print *, 'bytes per generic record:', storage_size(p%generics(1))/8
    print *,'generic registry capacity guards: 5 cases passed'
end program
