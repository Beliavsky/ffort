! SPDX-License-Identifier: MIT
program test_count_rank3_producer
    use fortfront_compiler
    use fortfront_ast,only:call_or_subscript_node,binary_op_node,assignment_node,identifier_node
    use frontend_compiler_type_queries,only:count_mask_rank
    use semantic_strict_argument_type_checker_types,only:strict_actual_argument_type
    use type_system_unified,only:mono_type_t
    use type_array_safe,only:safe_extract_array_rank
    implicit none
    character(*),parameter::nl=new_line('a')
    type(compiler_frontend_options_t)::opts
    type(compiler_frontend_result_t)::front,saved
    type(resolved_type_query_t)::typ
    integer::checks,i,j,root,mask,r,visits,depth,rank,oldrank,m,kw,original_args(3),modroot,modargs(2)
    logical,allocatable::visiting(:)
    type(mono_type_t)::actual,base
    type(binary_op_node)::dag
    opts%input_mode=INPUT_MODE_STANDARD
    opts%operating_mode=OPERATING_MODE_STRICT
    opts%standardize=.false.
    opts%run_semantics=.true.
    checks=0
    call check_call('count','count(a>0)',TINT,0,4)
    call check_call('count','count(a>0,dim=1)',TINT,2,4)
    call check_call('count','count(0<a,dim=2)',TINT,2,4)
    call check_call('count','count(mask=.not.(a<0),dim=3,kind=8)',TINT,2,8)
    call check_call('count','count(kind=8,dim=1,mask=(a>0).and.(0<a))',TINT,2,8)
    call check_call('count','count(modulo(a,5)==0,2)',TINT,2,4)
    call compile_frontend_from_string('program p'//nl//'integer::a(2,3,4)'//nl// &
      'call consume(count(modulo(a,5)==0,dim=2))'//nl//'contains'//nl// &
      'subroutine consume(x)'//nl//'integer::x(:,:)'//nl//'end subroutine'//nl//'end program',front,opts)
    if(.not.front%success())error stop 'COUNT typed association failed'
    root=0;mask=0
    do i=1,front%arena%entry_count
      if(.not.front%arena%has_node_at(i))cycle
      select type(node=>front%arena%entries(i)%node)
      type is(call_or_subscript_node)
       if(.not.allocated(node%name))cycle
       if(node%name=='count')then
        root=i;mask=node%arg_indices(1)
       endif
      end select
    enddo
    if(root==0.or.mask==0)error stop 'COUNT node missing'
    actual=strict_actual_argument_type(front%arena,root)
    call safe_extract_array_rank(actual,rank,base)
    if(rank/=2.or.base%kind/=TINT)error stop 'COUNT strict actual rank'
    checks=checks+1
    allocate(visiting(front%arena%entry_count));visiting=.false.
    visits=128;r=count_mask_rank(front%arena,mask,0,visits,visiting)
    if(r/=3)error stop 'COUNT bounded rank positive'
    checks=checks+1
    visits=0;r=count_mask_rank(front%arena,mask,0,visits,visiting)
    if(r/=-1)error stop 'COUNT visit limit'
    checks=checks+1
    visits=128;r=count_mask_rank(front%arena,mask,33,visits,visiting)
    if(r/=-1)error stop 'COUNT depth limit'
    checks=checks+1
    visits=128;r=count_mask_rank(front%arena,mask,0,visits,visiting(:1))
    if(r/=-1)error stop 'COUNT visiting storage bound'
    checks=checks+1
    select type(node=>front%arena%entries(mask)%node)
    type is(binary_op_node)
      j=node%right_index
      oldrank=front%arena%entries(j)%node%resolved_rank
      front%arena%entries(j)%node%resolved_rank=2
      visits=128;r=count_mask_rank(front%arena,mask,0,visits,visiting)
      if(r/=-1)error stop 'COUNT mismatched operand ranks'
      front%arena%entries(j)%node%resolved_rank=oldrank
      node%left_index=mask
      visits=128;r=count_mask_rank(front%arena,mask,0,visits,visiting)
      if(r/=-1)error stop 'COUNT cyclic operand tree'
    end select
    checks=checks+2
    call compile_frontend_from_string('program p'//nl//'integer::a(2,3,4)'//nl// &
      'print *,count(modulo(a,5)==0,dim=2)'//nl//'end program',front,opts)
    if(.not.front%success())error stop 'MOD operand guard baseline'
    modroot=0
    do i=1,front%arena%entry_count
      if(.not.front%arena%has_node_at(i))cycle
      select type(node=>front%arena%entries(i)%node)
      type is(call_or_subscript_node)
       if(.not.allocated(node%name))cycle
       if(node%name=='modulo')modroot=i
      end select
    enddo
    saved=front
    do m=1,3
      front=saved
      select type(node=>front%arena%entries(modroot)%node)
      type is(call_or_subscript_node)
       modargs=node%arg_indices
       select case(m)
       case(1)
        deallocate(node%arg_indices);allocate(node%arg_indices(0:1));node%arg_indices=modargs
       case(2);node%arg_indices(1)=modroot
       case(3);node%is_intrinsic=.false.;node%resolved_rank=0
       end select
      end select
      if(allocated(visiting))deallocate(visiting)
      allocate(visiting(front%arena%entry_count));visiting=.false.;visits=128
      r=count_mask_rank(front%arena,modroot,0,visits,visiting)
      if(m<3.and.r/=-1)error stop 'malformed MOD rank storage accepted'
      if(m==3.and.r/=0)error stop 'user MOD promoted to elemental rank'
      checks=checks+1
    enddo
    call compile_frontend_from_string('program p'//nl//'logical::a(2,3,4)'//nl// &
      'print *,count(mask=a,dim=2,kind=8)'//nl//'end program',front,opts)
    if(.not.front%success())error stop 'COUNT keyword baseline'
    do i=1,front%arena%entry_count
      if(.not.front%arena%has_node_at(i))cycle
      select type(node=>front%arena%entries(i)%node)
      type is(call_or_subscript_node)
       if(.not.allocated(node%name))cycle
       if(node%name=='count')root=i
      end select
    enddo
    saved=front
    do m=1,5
      front=saved
      select type(node=>front%arena%entries(root)%node)
      type is(call_or_subscript_node)
       node%resolved_type_found=.false.
       original_args=node%arg_indices;kw=node%arg_indices(2)
       select case(m)
       case(1)
        deallocate(node%arg_indices);allocate(node%arg_indices(0:2));node%arg_indices=original_args
       case(2);node%arg_indices(2)=node%arg_indices(1)
       case(3)
        select type(arg=>front%arena%entries(kw)%node)
        type is(assignment_node)
         select type(key=>front%arena%entries(arg%target_index)%node)
         type is(identifier_node);key%name='unknown'
         end select
        end select
       case(4)
        select type(arg=>front%arena%entries(kw)%node)
        type is(assignment_node);arg%is_walrus=.true.
        end select
       case(5);node%arg_indices(2)=0
       end select
      end select
      typ=query_resolved_type(front%arena,root)
      if(typ%found)error stop 'malformed COUNT keyword metadata accepted'
      checks=checks+1
    enddo
    call compile_frontend_from_string('program p'//nl//'logical::a(2,3,4)'//nl// &
      'print *,count(a)'//nl//'contains'//nl//'integer function count(x)'//nl// &
      'logical::x(2,3,4)'//nl//'count=7'//nl//'end function'//nl//'end program',front,opts)
    if(.not.front%success())error stop 'user COUNT producer baseline'
    do i=1,front%arena%entry_count
      if(.not.front%arena%has_node_at(i))cycle
      select type(node=>front%arena%entries(i)%node)
      type is(call_or_subscript_node)
       if(.not.allocated(node%name))cycle
       if(node%name/='count')cycle
       if(node%is_intrinsic.or.node%is_array_access)error stop 'user COUNT intrinsic identity'
       typ=query_resolved_type(front%arena,i)
       if(.not.typ%found.or.typ%rank/=0.or.typ%type_kind/=TINT)error stop 'user COUNT result rank'
       checks=checks+1
      end select
    enddo
    call compile_frontend_from_string('program p'//nl//'logical::a(2,3,4)'//nl// &
      'print *,count(a)'//nl//'end program',front,opts)
    if(.not.front%success())error stop 'DAG baseline'
    mask=0
    do i=1,front%arena%entry_count
      if(.not.front%arena%has_node_at(i))cycle
      select type(node=>front%arena%entries(i)%node)
      type is(call_or_subscript_node)
       if(.not.allocated(node%name))cycle
       if(node%name=='count')mask=node%arg_indices(1)
      end select
    enddo
    saved=front
    do depth=6,7
      front=saved;root=mask
      do j=1,depth
       dag%operator='.and.';dag%left_index=root;dag%right_index=root
       dag%resolved_type_found=.true.;dag%resolved_type_kind=TLOGICAL;dag%resolved_kind_value=4
       dag%resolved_rank=3
       call front%arena%push(dag,'binary_op');root=front%arena%size
      enddo
      if(allocated(visiting))deallocate(visiting)
      allocate(visiting(front%arena%entry_count));visiting=.false.;visits=128
      r=count_mask_rank(front%arena,root,0,visits,visiting)
      if(depth==6.and.r/=3)error stop 'bounded shared DAG positive'
      if(depth==7.and.r/=-1)error stop 'expanded shared DAG budget'
      checks=checks+1
    enddo
    print *, 'COUNT producer checks:',checks
contains
    subroutine check_call(name,expression,type_kind,rank,kind_value)
        character(*),intent(in)::name,expression
        integer,intent(in)::type_kind,rank,kind_value
        integer::i,found
        call compile_frontend_from_string('program p'//nl//'implicit none'//nl// &
            'integer::a(2,3,4)'//nl//'a=1'//nl//'print *,'//expression//nl//'end program',front,opts)
        if(.not.front%success()) then
            print *,expression
            if(allocated(front%error_msg))print *,front%error_msg
            error stop 'COUNT intrinsic producer compile failure'
        end if
        found=0
        do i=1,front%arena%entry_count
            if(.not.front%arena%has_node_at(i))cycle
            select type(node=>front%arena%entries(i)%node)
            type is(call_or_subscript_node)
                if(.not.allocated(node%name))cycle
                if(node%name/=name)cycle
                found=found+1
                typ=query_resolved_type(front%arena,i)
                if(.not.node%is_intrinsic.or.node%is_array_access.or..not.typ%found.or.typ%type_kind/=type_kind.or.typ%kind_value/=kind_value.or.typ%rank/=rank)then
                    print *,expression,typ%found,typ%type_kind,typ%kind_value,typ%rank
                    error stop 'COUNT intrinsic producer metadata differs'
                end if
            end select
        end do
        if(found/=1)error stop 'COUNT intrinsic producer node missing or duplicated'
        checks=checks+1
    end subroutine
end program
