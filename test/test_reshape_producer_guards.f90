module reshape_guard_lookup
 use ast_arena_modern,only:ast_arena_t
 use type_system_unified,only:mono_type_t
 implicit none
 type(mono_type_t)::provided
contains
 function lookup(a,idx) result(t)
 type(ast_arena_t),intent(inout)::a
 integer,intent(in)::idx
 type(mono_type_t)::t
 t=provided
 end function
end module
program test_reshape_producer_guards
 use reshape_guard_lookup
 use semantic_array_literal,only:infer_array_literal_type
 use semantic_array_intrinsics,only:infer_array_intrinsic_type
 use semantic_input_mode,only:INPUT_MODE_STANDARD,INPUT_MODE_LAZY
 use type_system_unified,only:create_mono_type,TINT,TARRAY
 use ast_nodes_core,only:array_literal_node,create_array_literal,call_or_subscript_node,assignment_node,identifier_node
 use ast_factory_core,only:push_literal
 use ast_base,only:LITERAL_INTEGER
 implicit none
 type(ast_arena_t)::arena
 type(array_literal_node)::literal
 type(call_or_subscript_node)::callnode
 type(assignment_node)::assignment
 type(identifier_node)::key
 type(mono_type_t)::got,t
 integer::idx,i,n,checks,kw
 checks=0
 idx=push_literal(arena,'1',LITERAL_INTEGER)
 provided=create_mono_type(TINT)
 literal=create_array_literal([idx,idx])
 got=infer_array_literal_type(arena,literal,lookup,INPUT_MODE_STANDARD)
 call expect(got%kind==TARRAY.and.got%size==2,'scalar total')
 provided=create_mono_type(TARRAY,args=[provided],array_size=2)
 provided=create_mono_type(TARRAY,args=[provided],array_size=3)
 got=infer_array_literal_type(arena,literal,lookup,INPUT_MODE_STANDARD)
 call expect(got%kind==TARRAY.and.got%size==12,'matrix flatten extent')
 t=got%get_arg(1);call expect(t%kind==TINT,'scalar base')
 deallocate(literal%element_indices);allocate(literal%element_indices(0:1));literal%element_indices=idx
 got=infer_array_literal_type(arena,literal,lookup,INPUT_MODE_STANDARD)
 call expect(got%kind==0,'lower-bound reject')
 literal=create_array_literal([0]);got=infer_array_literal_type(arena,literal,lookup,INPUT_MODE_STANDARD)
 call expect(got%kind==0,'missing child reject')
 literal=create_array_literal([idx])
 provided=create_mono_type(TINT)
 do i=1,17
 provided=create_mono_type(TARRAY,args=[provided],array_size=1)
 end do
 got=infer_array_literal_type(arena,literal,lookup,INPUT_MODE_STANDARD)
 call expect(got%kind==0,'depth reject')
 provided=create_mono_type(TARRAY)
 got=infer_array_literal_type(arena,literal,lookup,INPUT_MODE_STANDARD)
 call expect(got%kind==0,'missing type child reject')
 provided=create_mono_type(TINT)
 provided=create_mono_type(TARRAY,args=[provided],array_size=huge(i))
 provided=create_mono_type(TARRAY,args=[provided],array_size=2)
 got=infer_array_literal_type(arena,literal,lookup,INPUT_MODE_STANDARD)
 call expect(got%size<0,'overflow becomes unknown extent')
 ! Malformed RESHAPE actual storage and contradictory keyword wrapper.
 callnode%name='reshape';allocate(callnode%arg_indices(0:1));callnode%arg_indices=idx
 got=infer_array_intrinsic_type(arena,callnode,lookup)
 call expect(got%kind==0,'call lower-bound reject')
 deallocate(callnode%arg_indices);allocate(callnode%arg_indices(2));callnode%arg_indices=[idx,0]
 got=infer_array_intrinsic_type(arena,callnode,lookup)
 call expect(got%kind==0,'missing actual reject')
 key%name='source';call arena%push(key,'identifier');kw=arena%size
 assignment%target_index=kw;assignment%value_index=idx
 assignment%is_keyword_argument=.true.;assignment%is_walrus=.true.
 call arena%push(assignment,'assignment');callnode%arg_indices=[arena%size,idx]
 got=infer_array_intrinsic_type(arena,callnode,lookup)
 call expect(got%kind==0,'walrus reject')
 print '(a,i0,a)','PASS ',checks,' producer guard checks'
contains
 subroutine expect(ok,label)
 logical,intent(in)::ok
 character(*),intent(in)::label
 checks=checks+1
 if(.not.ok)then
 print *,label
 error stop 1
 end if
 end subroutine
end program
