program generic_rename_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    character(:), allocatable :: src
    character(4096) :: path
    integer :: n,u,k,g,m,local,pc,save_specific,j
    call get_command_argument(1,path)
    inquire(file=trim(path),size=n)
    if(n<1)stop 1
    allocate(character(n)::src)
    open(10,file=trim(path),status='old',access='stream',form='unformatted')
    read(10)src
    close(10)
    call parse_subset(src,p,d)
    if(d%code/=0)then
        print *,d%message
        stop 2
    end if
    call prove(.true.)
    if(.not.allocated(p%only_rename_symbols))stop 3
    u=0;k=0
    do j=1,p%nu
        if(p%use_scopes(j)>=0)cycle
        do n=1,p%n_only(j)
            if(p%only_names(n,j)/='print_stats_vec')cycle
            u=j;k=n
        end do
    end do
    if(u==0.or.k==0)stop 4
    g=-p%only_rename_symbols(k,u)
    if(g<1.or.g>p%ng)stop 5
    m=p%uses(u)
    if(p%modules(m)/='statistics'.or..not.valid_use_generic_rename(p,m,g))stop 6
    if(use_generic_alias(p,p%use_scopes(u),'print_stats_vec')/=g)stop 7
    if(use_generic_alias(p,p%use_scopes(u),'print_stats')/=0)stop 8
    if(use_generic_alias(p,0,'print_stats_vec')/=0)stop 9
    local=0
    do j=1,p%ng
        if(p%generics(j)%module_id==-p%use_scopes(u).and.p%generics(j)%name=='print_stats')local=j
    end do
    if(local==0)stop 10
    p%only_rename_symbols(k,u)=-local
    if(valid_use_renames(p))stop 11
    call prove(.false.)
    p%only_rename_symbols(k,u)=-max_generics-1
    if(valid_use_renames(p))stop 12
    p%only_rename_symbols(k,u)=-g
    p%only_names(k,u)='spoofed_rename'
    call prove(.false.)
    p%only_names(k,u)='print_stats_vec'
    pc=0
    do j=1,p%nc
        if(p%code(j)%op==op_call.and.p%code(j)%generic_id==g)pc=j
    end do
    if(pc==0)stop 13
    save_specific=p%code(pc)%symbol
    p%code(pc)%symbol=p%generics(local)%procedures(1)
    call prove(.false.)
    p%code(pc)%symbol=save_specific
    call prove(.true.)
    print '(a)','generic alias owner, source alias spelling and chosen CALL specific guarded'
contains
    subroutine prove(want)
        logical,intent(in)::want
        d=diagnostic_t()
        call verify_frontend(src,p,d)
        if((d%code==0).neqv.want)then
            if(allocated(d%message))print *,d%message
            stop 14
        end if
    end subroutine
end program
