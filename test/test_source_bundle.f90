! SPDX-License-Identifier: MIT
program test_source_bundle
    use fi_ir,only:program_t,diagnostic_t
    use fi_parser,only:parse_subset
    use fi_driver,only:compile_program
    use fi_source_bundle
    implicit none
    character(*),parameter::nl=new_line('a'),module_text='module m'//nl// &
        'integer,parameter::n=7'//nl//'end module'//nl
    character(*),parameter::main_text='program p'//nl//'use m'//nl//'print *,n'//nl//'end program'//nl
    character(*),parameter::one='113 module.f90',two='113 main.f90 ',three='113 empty.f90'
    character(32)::paths(3)
    integer::lengths(3),checks=0,k,u,ios
    type(source_bundle_t)::bundle
    type(program_t)::prog
    type(diagnostic_t)::d
    character(:),allocatable::source,filename
    paths=[character(32)::one,two,three];lengths=[len(one),len(two),len(three)]
    call write_file(one,module_text)
    call write_file(two,main_text)
    call write_file(three,'')
    d=diagnostic_t();filename=''
    call load_source_bundle(paths,lengths,bundle,source,filename,d)
    call check(d%code==0.and.bundle%ready,'load ordered bundle')
    call check(bundle%count==3,'count')
    call check(all(bundle%starts(:3)==[1,5,10]),'separator-aware line starts')
    call check(source==module_text//nl//main_text//nl,'exact bytes plus separators')
    call compile_program(source,prog,d,bundle%starts(:3))
    call check(d%code==0,'compile modules and main with empty trailing file')
    d%line=prog%end_line;call map_source_diagnostic(bundle,d,filename)
    call check(filename==two.and.len(filename)==len(two),'actual main owner preserves trailing filename blank')
    call check(d%line==4,'main final local line')
    do k=1,3
        d=diagnostic_t();d%code=1;d%line=bundle%starts(k);d%column=3
        call map_source_diagnostic(bundle,d,filename)
        call check(filename==paths(k)(:lengths(k)).and.d%line==1.and.d%column==3,'each file first line')
    end do
    d=diagnostic_t();d%code=1;d%line=4
    call map_source_diagnostic(bundle,d,filename)
    call check(filename==one.and.d%line==4,'separator maps previous EOF')
    d=diagnostic_t();d%code=1
    call map_source_diagnostic(bundle,d,filename)
    call check(filename=='<sources>','unlocated combined diagnostic honest context')
    call write_file(one,'module m'//nl)
    call write_file(two,'end module'//nl//'program p'//nl//'end'//nl)
    d=diagnostic_t();call load_source_bundle(paths(:2),lengths(:2),bundle,source,filename,d)
    call check(d%code==0,'lexically complete split module loads')
    call compile_program(source,prog,d,bundle%starts(:2))
    call check(d%code==1.and.index(d%message,'crosses')>0,'parser-owned module boundary rejects')
    call map_source_diagnostic(bundle,d,filename)
    call check(filename==two.and.d%line==1,'split module maps next file boundary')
    call write_file(one,'program p'//nl//'integer::i'//nl)
    call write_file(two,'i=1'//nl//'end'//nl)
    d=diagnostic_t();call load_source_bundle(paths(:2),lengths(:2),bundle,source,filename,d)
    call compile_program(source,prog,d,bundle%starts(:2))
    call check(d%code==1.and.index(d%message,'crosses')>0,'parser-owned main boundary rejects')
    call write_file(one,'module m'//nl//'integer::i &'//nl//'! trailing'//nl)
    d=diagnostic_t();call load_source_bundle(paths(:2),lengths(:2),bundle,source,filename,d)
    call check(d%code==1.and.index(d%message,'Continuation')>0,'EOF continuation rejects independently')
    call check(filename==one.and..not.bundle%ready,'lexical failure retains original filename')
    call write_file(one,'module m'//nl//'character(2)::s="bad')
    d=diagnostic_t();call load_source_bundle(paths(:2),lengths(:2),bundle,source,filename,d)
    call check(d%code==1.and.d%line==2.and.index(d%message,'Unterminated')>0,'original literal error line')
    do k=1,3
        open(newunit=u,file=paths(k)(:lengths(k)),status='old',iostat=ios)
        if(ios==0)close(u,status='delete')
    end do
    d=diagnostic_t();call load_source_bundle(paths(:2),lengths(:2),bundle,source,filename,d)
    call check(d%code==1.and.filename==one,'missing file diagnostic owner')
    d=diagnostic_t();call parse_subset('program p'//nl//'end'//nl,prog,d,[2])
    call check(d%code==1,'invalid public boundary map rejected')
    print *,checks,' source bundle checks passed'
contains
    subroutine write_file(path,text)
        character(*),intent(in)::path,text
        integer::unit,status
        open(newunit=unit,file=path,status='replace',access='stream',form='unformatted',iostat=status)
        if(status/=0)error stop 'fixture creation failed'
        write(unit)text
        close(unit)
    end subroutine
    subroutine check(ok,label)
        logical,intent(in)::ok
        character(*),intent(in)::label
        checks=checks+1
        if(.not.ok)then
            print *,'FAIL ',label
            if(allocated(d%message))print *,d%message
            error stop 1
        end if
    end subroutine
end program
