program test_intentless_pointer_guards
    use, intrinsic :: iso_fortran_env, only: error_unit
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(*),parameter :: nl=new_line('a')
    character(*),parameter :: src='module m'//nl//'implicit none'//nl//'contains'//nl// &
      'subroutine drop(p)'//nl//'integer,pointer::p(:)'//nl// &
      'if(.not.associated(p))error stop 1'//nl//'nullify(p)'//nl//'end subroutine'//nl//'end module'//nl// &
      'program test'//nl//'use m,only:drop'//nl//'implicit none'//nl// &
      'integer,target::a(2)'//nl//'integer,pointer::p(:)'//nl//'a=11'//nl//'p=>a'//nl// &
      'call drop(p)'//nl//'if(associated(p).or.any(a/=11))error stop 2'//nl//'end program'//nl
    type(program_t)::p,q
    type(diagnostic_t)::d
    integer::s,k,f,n
    n=0;s=0;f=0
    call parse_subset(src,p,d)
    call require(d%code==0,'parse actual written omission')
    call verify_frontend(src,p,d)
    call require(d%code==0,'independent producer proof')
    do k=1,p%ns
        if(p%symbols(k)%is_pointer.and.p%symbols(k)%is_dummy)s=k
    end do
    call require(s>0,'bound the written formal')
    f=p%symbols(s)%scope
    call require(p%symbols(s)%dummy_intent==0,'not an invented explicit INTENT')
    call require(valid_intentless_pointer_dummy(p,s),'validated narrow formal')
    call require(assumed_size_data_intent(p%symbols(s))==3,'conservatively classify descriptor copyback')
    call execute_program(p,d)
    call require(d%code==0,'preserve entry association, nullify and copy descriptor back')

    q=p;q%symbols(s)%dummy_intent=3
    d=diagnostic_t()
    call verify_frontend(src,q,d)
    call require(d%code/=0,'explicit INOUT cache cannot replace source omission')
    q=p;q%symbols(s)%dummy_intent=2
    d=diagnostic_t()
    call verify_frontend(src,q,d)
    call require(d%code/=0,'explicit OUT cache cannot replace source omission')
    q=p;q%symbols(s)%is_dummy=.false.
    d=diagnostic_t()
    call verify_frontend(src,q,d)
    call require(d%code/=0,'POINTER is not a local variable')
    q=p;q%symbols(s)%is_optional=.true.
    call reject('OPTIONAL omitted descriptor rejected')
    q=p;q%symbols(s)%is_target=.true.
    call reject('forged TARGET rejected')
    q=p;q%procedures(f)%is_pure=.true.
    call reject('PURE omitted descriptor rejected')
    q=p;q%procedures(f)%args(1)=0
    call reject('missing formal membership rejected')
    q=p;q%symbols(s)%upper_bound=1
    call reject('forged fixed-shape cap rejected')
    q=p;q%symbols(s)%intentless_scalar=.true.
    call reject('incompatible legacy scalar effects rejected')
    write(*,'(a,i0)')'intentless POINTER guards: ',n
contains
    subroutine reject(label)
        character(*),intent(in)::label
        d=diagnostic_t()
        call require(.not.valid_intentless_pointer_dummy(q,s),label)
        call execute_program(q,d)
        call require(d%code/=0,label//' at runtime')
    end subroutine
    subroutine require(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        n=n+1
        if(ok)return
        write(error_unit,'(a)')label
        if(allocated(d%message))write(error_unit,'(a)')d%message
        error stop 1
    end subroutine
end
