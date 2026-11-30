! SPDX-License-Identifier: MIT
program test_main_host_out_column_guards
    use fi_ir
    use fi_parser, only: parse_subset
    use fi_frontend, only: verify_frontend
    use fi_runtime, only: execute_program
    implicit none
    character(1),parameter :: nl=achar(10)
    character(*),parameter :: sample= &
        'module fields_m'//nl// &
        'implicit none'//nl// &
        'contains'//nl// &
        'subroutine set_columns(src,aux,status,predictions,residuals)'//nl// &
        'real(8),intent(in)::src(:,:),aux(:)'//nl// &
        'integer,intent(out)::status'//nl// &
        'real(8),intent(out),optional::predictions(:),residuals(:)'//nl// &
        'status=0'//nl// &
        'if (present(predictions)) then'//nl// &
        '   status=status+size(predictions)'//nl// &
        '   if (size(predictions)>0) predictions(1)=src(1,1)+aux(1)'//nl// &
        'end if'//nl// &
        'if (present(residuals)) then'//nl// &
        '   status=status+10*size(residuals)'//nl// &
        '   if (size(residuals)>0) residuals(size(residuals))=src(2,2)-aux(2)'//nl// &
        'end if'//nl// &
        'end subroutine set_columns'//nl// &
        'end module fields_m'//nl// &
        ''//nl// &
        'program demo'//nl// &
        'use fields_m,only:set_columns'//nl// &
        'implicit none'//nl// &
        'real(8),allocatable::design(:,:,:),basis(:,:),predicted(:,:),remain(:,:)'//nl// &
        'integer::column,status'//nl// &
        'allocate(design(-1:1,3:4,-2:-1),basis(-1:1,3:4),predicted(-1:1,3:4),remain(-1:1,3:4))'//nl// &
        'design=5.0_8'//nl// &
        'basis=2.0_8'//nl// &
        'predicted=-90.0_8'//nl// &
        'remain=-70.0_8'//nl// &
        'column=4'//nl// &
        'call apply()'//nl// &
        'print ''(5(i0,1x))'',status,int(predicted(-1,4)),int(remain(1,4)),int(predicted(0,3)),int(remain(0,3))'//nl// &
        'contains'//nl// &
        'subroutine apply()'//nl// &
        'call set_columns(design(:,column,:),basis(:,column),status,predictions=predicted(:,column),residuals=remain(:,column))'//nl// &
        'end subroutine apply'//nl// &
        'end program demo'//nl
    type(program_t)::p
    type(diagnostic_t)::d
    integer::k,pc,one,two,alias,save_owner,save_selector
    call parse_subset(sample,p,d)
    call expect(d%code==0,'parse')
    call verify_frontend(sample,p,d)
    call expect(d%code==0,'match source')
    pc=0
    do k=1,p%nc
        if(p%code(k)%scope==0.or.p%code(k)%op/=op_call)cycle
        if(valid_main_host_out_column_call(p,p%code(k)))pc=k
    end do
    call expect(pc>0,'guarded instruction')
    associate(ins=>p%code(pc))
    one=ins%items(4); two=ins%items(5); alias=ins%items(2)
    save_owner=p%expressions(two)%symbol
    p%expressions(two)%symbol=p%expressions(one)%symbol
    call expect(.not.valid_main_host_out_column_call(p,ins),'cannot alias two OUT owners')
    d=diagnostic_t(); call execute_program(p,d)
    call expect(d%code/=0,'native execution rejects aliased writable storage')
    p%expressions(two)%symbol=p%expressions(alias)%symbol
    call expect(.not.valid_main_host_out_column_call(p,ins),'cannot substitute readonly input owner')
    p%expressions(two)%symbol=save_owner
    save_selector=p%expressions(two)%left2
    p%expressions(two)%left2=0
    call expect(.not.valid_main_host_out_column_call(p,ins),'cannot drop the scalar selector')
    p%expressions(two)%left2=save_selector
    p%expressions(two)%column=p%expressions(one)%column
    d=diagnostic_t(); call verify_frontend(sample,p,d)
    call expect(d%code/=0,'cannot borrow the physical occurrence from another keyword')
    end associate
    print '(a)','PASS: MAIN optional OUT column guards'
contains
    subroutine expect(ok,why)
        logical,intent(in)::ok
        character(*),intent(in)::why
        if(ok)return
        print '(a)',why
        if(allocated(d%message))print '(a)',d%message
        error stop 1
    end subroutine
end program
