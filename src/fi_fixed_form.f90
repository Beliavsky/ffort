! SPDX-License-Identifier: MIT
module fi_fixed_form
    use fi_ir,only:diagnostic_t,fail,lower
    use fi_limits,only:max_source_bytes
    implicit none
    private
    public::is_fixed_filename,normalize_fixed_source
contains
    logical function is_fixed_filename(path) result(fixed)
        character(*),intent(in)::path
        integer::p,j
        character(:),allocatable::suffix
        p=0
        do j=len(path),1,-1
            if(path(j:j)=='/'.or.path(j:j)==achar(92))exit
            if(path(j:j)=='.')then
                p=j;exit
            end if
        end do
        fixed=.false.
        if(p==0)return
        suffix=lower(path(p:))
        fixed=suffix=='.f'.or.suffix=='.for'.or.suffix=='.ftn'
    end function
    subroutine normalize_fixed_source(raw,text,diag)
        character(*),intent(in)::raw
        character(:),allocatable,intent(out)::text
        type(diagnostic_t),intent(inout)::diag
        integer,allocatable::starts(:),ends(:),code_end(:)
        logical,allocatable::amp(:),newline(:)
        integer::n,j,k,a,b,w,c,last,nout,at,ios,original_line
        logical::continuation,has_label,closed
        character::q,ch,previous,next
        if(diag%code/=0)return
        if(len(raw)>max_source_bytes)then
            call fail(diag,'Fixed-form source exceeds byte limit');return
        end if
        n=1
        do j=1,len(raw)
            if(raw(j:j)==achar(10))n=n+1
        end do
        allocate(starts(n),ends(n),code_end(n),amp(n),newline(n),stat=ios)
        if(ios/=0)then
            call fail(diag,'Cannot allocate fixed-form record map');return
        end if
        starts=1;ends=0;code_end=0;amp=.false.;newline=.false.
        k=1;starts(1)=1
        do j=1,len(raw)
            if(raw(j:j)/=achar(10))cycle
            ends(k)=j-1;newline(k)=.true.;k=k+1;starts(k)=j+1
        end do
        ends(n)=len(raw);last=0
        do k=1,n
            a=starts(k);b=ends(k)
            if(b>=a)then
                if(raw(b:b)==achar(13))b=b-1
            end if
            w=min(72,max(0,b-a+1))
            if(w==0)cycle
            ch=raw(a:a)
            if(vendor_directive(raw(a:a+w-1)))then
                call fail(diag,'Compiler directives are unsupported in fixed form',k,1);return
            end if
            if(ch=='c'.or.ch=='C'.or.ch=='*'.or.ch=='!')cycle
            if(ch=='d'.or.ch=='D'.or.ch=='#')then
                call fail(diag,'Fixed-form debug/preprocessor records are unsupported',k,1);return
            end if
            do j=0,w-1
                c=iachar(raw(a+j:a+j))
                if(c<32.or.c>126)then
                    call fail(diag,'Fixed-form significant columns require ASCII without tabs',k,j+1);return
                end if
            end do
            has_label=.false.;closed=.false.
            do j=1,min(5,w)
                ch=raw(a+j-1:a+j-1)
                if(ch==' ')then
                    if(has_label)closed=.true.
                else if(ch>='0'.and.ch<='9')then
                    if(closed)then
                        call fail(diag,'Embedded blanks in fixed-form labels are unsupported',k,j);return
                    end if
                    has_label=.true.
                else
                    call fail(diag,'Fixed-form label field must contain decimal digits or blanks',k,j);return
                end if
            end do
            continuation=.false.
            if(w>=6)continuation=raw(a+5:a+5)/=' '.and.raw(a+5:a+5)/='0'
            if(continuation.and.has_label)then
                call fail(diag,'Fixed-form continuation record cannot carry a label',k,1);return
            end if
            q=' ';original_line=0;c=0;j=7
            do while(j<=w)
                ch=raw(a+j-1:a+j-1)
                if(q/=' ')then
                    if(ch==q)then
                        if(j<w)then
                            if(raw(a+j:a+j)==q)then
                                c=j+1;j=j+2;cycle
                            end if
                        end if
                        q=' '
                    end if
                else
                    if(ch=='!')then
                        if(vendor_directive(raw(a+j-1:a+w-1)))then
                            call fail(diag,'Compiler directives are unsupported in fixed form',k,j);return
                        end if
                        exit
                    end if
                    if(ch=='"'.or.ch=="'")then
                        q=ch;original_line=j
                    else if(ch=='&')then
                        call fail(diag,'Free-form ampersands in fixed-form statement fields are unsupported',k,j);return
                    end if
                end if
                if(ch/=' ')c=j
                j=j+1
            end do
            if(q/=' ')then
                call fail(diag,'Continued or unterminated fixed-form character literals are unsupported',k,original_line);return
            end if
            if(c==0)then
                if(has_label.or.continuation)then
                    call fail(diag,'Empty labeled or continuation fixed-form record is unsupported',k,6);return
                end if
                cycle
            end if
            code_end(k)=c
            call check_atoms(raw(a:a+c-1),k,diag)
            if(diag%code/=0)return
            if(continuation)then
                if(last==0)then
                    call fail(diag,'Fixed-form continuation requires a preceding statement in this file',k,6);return
                end if
                j=7
                do while(j<=c)
                    if(raw(a+j-1:a+j-1)/=' ')exit
                    j=j+1
                end do
                previous=raw(starts(last)+code_end(last)-1:starts(last)+code_end(last)-1)
                next=raw(a+j-1:a+j-1)
                if((atom_char(previous).and.atom_char(next)).or. &
                   index('|**|//|<=|>=|==|/=|=>|::|', '|'//previous//next//'|')>0.or. &
                   ((previous=="'".or.previous=='"').and.(next=="'".or.next=='"')))then
                    call fail(diag,'Split tokens across fixed-form continuation records are unsupported',k,j);return
                end if
                amp(last)=.true.
            end if
            last=k
        end do
        nout=count(newline)
        do k=1,n
            nout=nout+code_end(k)
            if(amp(k))nout=nout+1
            if(nout>max_source_bytes)then
                call fail(diag,'Normalized fixed-form source exceeds byte limit',k,1);return
            end if
        end do
        allocate(character(nout)::text,stat=ios)
        if(ios/=0)then
            call fail(diag,'Cannot allocate normalized fixed-form source');return
        end if
        at=1
        do k=1,n
            c=code_end(k)
            if(c>0)then
                text(at:at+c-1)=raw(starts(k):starts(k)+c-1)
                text(at+5:at+5)=' '
                at=at+c
                if(amp(k))then
                    text(at:at)='&';at=at+1
                end if
            end if
            if(newline(k))then
                text(at:at)=achar(10);at=at+1
            end if
        end do
    end subroutine
    logical function vendor_directive(line) result(directive)
        character(*),intent(in)::line
        character(:),allocatable::tail
        directive=.false.
        if(len(line)<2)return
        if(index('cC*!',line(1:1))==0)return
        tail=lower(adjustl(line(2:)))
        directive=index(tail,'dec$')==1.or.index(tail,'dir$')==1.or. &
            index(tail,'gcc$')==1.or.index(tail,'$')==1
    end function
    logical function atom_char(c) result(atom)
        character,intent(in)::c
        atom=(c>='a'.and.c<='z').or.(c>='A'.and.c<='Z').or.(c>='0'.and.c<='9').or.c=='_'.or.c=='.'
    end function
    subroutine check_atoms(line,number,diag)
        character(*),intent(in)::line
        integer,intent(in)::number
        type(diagnostic_t),intent(inout)::diag
        integer::i,j,previous_end,kind,previous_kind
        character::q,c
        character(:),allocatable::word,previous_word,before_word
        i=7;previous_end=0;previous_kind=0;previous_word='';before_word=''
        do while(i<=len(line))
            c=line(i:i)
            if(c==' ')then
                i=i+1;cycle
            end if
            j=i;kind=0
            if((c>='a'.and.c<='z').or.(c>='A'.and.c<='Z').or.c=='_')then
                kind=1;i=i+1
                do while(i<=len(line))
                    if(.not.atom_char(line(i:i)).or.line(i:i)=='.')exit
                    i=i+1
                end do
            else if(c>='0'.and.c<='9')then
                kind=2;i=i+1
                do while(i<=len(line))
                    if(line(i:i)<'0'.or.line(i:i)>'9')exit
                    i=i+1
                end do
                if(i<=len(line))then
                    if(line(i:i)=='h'.or.line(i:i)=='H')then
                        call fail(diag,'Hollerith literals are unsupported in fixed form',number,j);return
                    end if
                end if
                do while(i<=len(line))
                    if(.not.atom_char(line(i:i)))exit
                    i=i+1
                end do
            else if(c=='"'.or.c=="'")then
                kind=3;q=c;i=i+1
                do while(i<=len(line))
                    if(line(i:i)==q)then
                        if(i<len(line))then
                            if(line(i+1:i+1)==q)then
                                i=i+2;cycle
                            end if
                        end if
                        i=i+1;exit
                    end if
                    i=i+1
                end do
            else
                i=i+1
                if(c=='.')then
                    do while(i<=len(line))
                        if(line(i:i)=='.')then
                            i=i+1;exit
                        end if
                        if(.not.atom_char(line(i:i)))exit
                        i=i+1
                    end do
                end if
            end if
            word=lower(line(j:i-1))
            if(previous_kind>0.and.kind>0.and.j>previous_end+1)then
                if(.not.(previous_kind==1.and.keyword_gap(previous_word)).and. &
                   .not.(previous_kind==2.and.before_word=='do'.and.kind==1))then
                    call fail(diag,'Embedded blanks between fixed-form tokens are unsupported',number,j);return
                end if
            end if
            before_word=previous_word;previous_word=word;previous_kind=kind;previous_end=i-1
        end do
    end subroutine
    logical function keyword_gap(word) result(ok)
        character(*),intent(in)::word
        select case(word)
        case('program','module','subroutine','function','call','use','integer','real','logical','complex', &
             'character','double','precision','type','class','interface','procedure','pure','impure', &
             'elemental','recursive','implicit','end','else','select','case','do','while','concurrent', &
             'go','goto','to','error','stop','print','block','data','exit','cycle')
            ok=.true.
        case default;ok=.false.
        end select
    end function
end module
