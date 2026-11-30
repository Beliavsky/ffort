program test_size_metadata
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fortfront_compiler
    use ast_nodes_core, only: call_or_subscript_node
    use type_system_unified, only: TINT, TREAL
    implicit none
    type(program_t) :: p
    type(diagnostic_t) :: d
    type(compiler_frontend_options_t) :: opts
    type(compiler_frontend_result_t) :: front
    type(resolved_type_query_t) :: q
    character(*), parameter :: nl = new_line('a')
    character(:), allocatable :: source, expression
    integer :: f, m, e, j, checks, found
    checks = 0
    opts%input_mode = INPUT_MODE_STANDARD
    opts%operating_mode = OPERATING_MODE_STRICT
    opts%standardize = .false.
    opts%run_semantics = .true.
    do f = 1, 6
        select case (f)
        case (1); expression = 'size(a)'
        case (2); expression = 'size(a,1)'
        case (3); expression = 'size(array=a)'
        case (4); expression = 'size(array=a,dim=1)'
        case (5); expression = 'size(dim=1,array=a)'
        case (6); expression = 'size(a,dim=1)'
        end select
        source = module_source(expression, 'integer,intent(in)::a(:)')
        do m = 0, 3
            call parse_subset(source,p,d)
            call expect(d%code == 0, 'subset parse')
            e = 0
            do j = 1, p%ne
                if (p%expressions(j)%kind /= ex_call) cycle
                if (p%expressions(j)%op == 'size') e = j
            end do
            call expect(e > 0, 'SIZE expression retained')
            select case (m)
            case (1); p%expressions(e)%rank = 1
            case (2); p%expressions(e)%typ = ty_real
            case (3); p%expressions(e)%real_kind = 8
            end select
            call verify_frontend(source,p,d)
            call expect((d%code == 0) .eqv. (m == 0), 'exact adapter result metadata')
        end do
        call compile_frontend_from_string(source,front,opts)
        call expect(front%success(), 'canonical compile')
        found = 0
        do j = 1, front%arena%entry_count
            if (.not.front%arena%has_node_at(j)) cycle
            select type (node => front%arena%entries(j)%node)
            type is (call_or_subscript_node)
                if (node%name /= 'size') cycle
                q = query_resolved_type(front%arena,j)
                call expect(node%is_intrinsic, 'SIZE intrinsic binding')
                call expect(q%found.and.q%type_kind==TINT.and.q%kind_value==4.and.q%rank==0, 'canonical SIZE scalar integer')
                found = found+1
            end select
        end do
        call expect(found == 1, 'one canonical SIZE node')
    end do
    ! KIND remains a frontend-only inquiry here: the subset parser still
    ! intentionally rejects SIZE KIND, so do not claim execution support.
    do f = 1, 3
        select case (f)
        case (1); expression = 'size(a,1,8)'
        case (2); expression = 'size(array=a,kind=8)'
        case (3); expression = 'size(kind=8,dim=1,array=a)'
        end select
        source = 'module m'//nl//'contains'//nl//'integer(8) function test(a) result(z)'//nl// &
            'integer,intent(in)::a(:)'//nl//'z='//expression//nl//'end function'//nl//'end module'
        call compile_frontend_from_string(source,front,opts)
        call expect(front%success(), 'canonical KIND source')
        found = 0
        do j = 1, front%arena%entry_count
            if (.not.front%arena%has_node_at(j)) cycle
            select type (node => front%arena%entries(j)%node)
            type is (call_or_subscript_node)
                if (node%name /= 'size') cycle
                q = query_resolved_type(front%arena,j)
                call expect(q%found.and.q%type_kind==TINT.and.q%kind_value==8.and.q%rank==0, 'canonical SIZE KIND metadata')
                found = found+1
            end select
        end do
        call expect(found == 1, 'one KIND SIZE call')
    end do
    ! A user procedure with this spelling must keep its declared REAL result.
    source = 'module m'//nl//'contains'//nl//'real function size(x) result(y)'//nl// &
        'real,intent(in)::x'//nl//'y=x+1.0'//nl//'end function'//nl//'end module'//nl// &
        'program p'//nl//'use m'//nl//'print *,size(2.0)'//nl//'end program'
    call compile_frontend_from_string(source,front,opts)
    call expect(front%success(), 'shadow source compiles')
    found = 0
    do j = 1, front%arena%entry_count
        if (.not.front%arena%has_node_at(j)) cycle
        select type (node => front%arena%entries(j)%node)
        type is (call_or_subscript_node)
            if (node%name /= 'size') cycle
            q = query_resolved_type(front%arena,j)
            call expect(.not.node%is_intrinsic, 'user SIZE not intrinsic')
            call expect(q%found.and.q%type_kind==TREAL.and.q%kind_value==4.and.q%rank==0, 'user SIZE REAL metadata')
            found = found+1
        end select
    end do
    call expect(found == 1, 'one user SIZE call')
    print '(a,i0,a)', 'PASS ',checks,' SIZE metadata checks'
contains
    function module_source(expr, decl) result(s)
        character(*), intent(in) :: expr, decl
        character(:), allocatable :: s
        s = 'module m'//nl//'interface pick'//nl//'module procedure pick_i'//nl//'end interface'//nl// &
            'contains'//nl//'elemental integer function pick_i(x) result(y)'//nl// &
            'integer,intent(in)::x'//nl//'y=x'//nl//'end function'//nl// &
            'integer function test(a) result(z)'//nl//decl//nl//'z=pick('//expr//')'//nl// &
            'end function'//nl//'end module'//nl//'program p'//nl//'use m'//nl// &
            'integer::a(2)=[1,2]'//nl//'print *,test(a)'//nl//'end program'
    end function module_source
    subroutine expect(ok,label)
        logical, intent(in) :: ok
        character(*), intent(in) :: label
        checks = checks+1
        if (.not.ok) then
            print *,label,f,m,d%code
            if (allocated(d%message)) print *,d%message
            error stop 1
        end if
    end subroutine expect
end program test_size_metadata
