import OwnerPosition
import OwnerClose

namespace Program.OwnerThree
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerAdmission OwnerEntry OwnerImage OwnerScratch
open OwnerPair (message program)

/-! The third account can be a second margin or an isolated child.
Its original metadata survives preparation of the first margin. -/

abbrev other (i : Ptr) (xs : List SerializedAccSpec) := accPtr i xs 2
abbrev second (i : Ptr) (xs : List SerializedAccSpec) := AccountView.dataPtr (other i xs)

structure InputView (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec)
    (r : Runtime) (o a c : Raw) (len : Ptr) (data : Bytes) : Prop where
  serialized : ValidSerializedInput s i xs len
  count : xs.length = 3
  length : data.length = len.toNat
  ix : BytesAt s (message i xs) data
  owner : s.mem (signer i xs) = ABI.nonDupMarker
  signed : s.readU8 (signer i xs+ABI.accIsSignerOffset) ≠ 0 ↔ o.signer = true
  first : OwnerMargin.View s (signer i xs) (acc i xs) (program i xs len) r o a
  info : Meta s (other i xs) c
  writable : s.readU8 (other i xs+ABI.accIsWritableOffset) ≠ 0 ↔ c.account.writable = true
  above : s.stackSp.toNat ≤ (other i xs+ABI.accIsWritableOffset).toNat
  child : BytesAt s (second i xs) c.data
  apart : (parent i xs).toNat + 1698 ≤ (second i xs).toNat
  endData : (second i xs).toNat + c.data.length ≤ (message i xs).toNat

abbrev Checked (s t : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  marginAddress (signer i xs) (acc i xs) (program i xs len) s = .ok () t

structure After (s t : SvmState) (i : Ptr) (xs : List SerializedAccSpec)
    (r : Runtime) (a c : Raw) (len : Ptr) (data : Bytes) : Prop where
  ready : OwnerMargin.Ready s t (acc i xs) a
  info : Meta t (other i xs) c
  first : Meta t (acc i xs) a
  id : Address.Stored t (program i xs len) r.clearing
  writable : t.readU8 (other i xs+ABI.accIsWritableOffset) ≠ 0 ↔ c.account.writable = true
  child : BytesAt t (second i xs) c.data
  ix : BytesAt t (message i xs) data

theorem after {s : SvmState} {i len : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o a c : Raw} {data : Bytes} {t : SvmState}
    (link : InputView s i xs r o a c len data) (addr : Checked s t i xs len) :
    After s t i xs r a c len data := by
  have frame := marginFrame s t _ _ _ link.first.space addr
  have room := link.first.space
  have sp : t.stackSp.toNat + 104 = s.stackSp.toNat := by
    rw [frame.sp,u64_sub_toNat_noWrap (by exact room),show (104:UInt64).toNat = 104 by rfl]
    omega
  have le : t.stackSp.toNat ≤ s.stackSp.toNat := by omega
  have above : s.stackSp.toNat ≤ (parent i xs).toNat := link.first.aboveM
  have sep := link.apart
  have tail := link.endData
  refine ⟨⟨keepInput link.first.margin above frame,frame,?_,sp⟩,metaAfter link.info frame le,
    metaAfter link.first.info frame le,storedAfter link.first.clearing frame le,?_,
    keepInput link.child (by omega) frame,keepInput link.ix (by omega) frame⟩
  · have k : checkKey (s.stackSp-104) 4 (program i xs len) 72 (AccountView.keyPtr (acc i xs))
        (marginArgs s (signer i xs) (acc i xs)) = .ok () t := addr
    rw [OwnerEvents.checkedAddress k]
    simp only [marginArgs,OwnerEvents.pairTrace,OwnerEvents.wordTrace]
    rfl
  · rw [SvmState.readU8,frame.keep _ link.above]
    exact link.writable

abbrev seed (a c : Raw) :=
  Seed.isolated a.account.key (UInt32.ofNat (read c.data 53 4)) (UInt16.ofNat (read c.data 42 2))

structure Linked (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec)
    (r : Runtime) (o a c : Raw) (len : Ptr) (data : Bytes) : Prop
    extends InputView s i xs r o a c len data where
  size : c.data.length = 157
  room : 224 ≤ s.stackSp.toNat
  address : ∀ t, Checked s t i xs len → r.derive (seed a c) (byte c 9) =
    OwnerPosition.key t (acc i xs) (other i xs) (program i xs len)

structure Initialized (r : Runtime) (o a c : Raw) : Prop where
  first : OwnerMargin.Initialized r o a
  writable : c.account.writable = true
  program : c.account.program = r.clearing
  tag : c.data.take 8 = [103,169,71,192,114,182,83,62]
  parentKey : key c 10 = a.account.key
  address : r.derive (seed a c) (byte c 9) = some c.account.key

theorem header {s : SvmState} {i len : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o a c : Raw} {data : Bytes} {t : SvmState}
    (link : Linked s i xs r o a c len data) (addr : Checked s t i xs len) :
    OwnerPosition.Authorized t (acc i xs) (other i xs) (program i xs len) ↔
    c.account.writable = true ∧ c.account.program = r.clearing ∧
    c.data.take 8 = [103,169,71,192,114,182,83,62] ∧ key c 10 = a.account.key := by
  have x := after link.toInputView addr
  have cs := link.size
  have prog : AccountImage.KeyAt t (AccountView.ownerPtr (other i xs)) c.account.program :=
    x.info.program.bytes.data
  have id : AccountImage.KeyAt t (program i xs len) r.clearing := x.id.bytes.data
  have ma : AccountImage.KeyAt t (AccountView.keyPtr (acc i xs)) a.account.key :=
    x.first.address.bytes.data
  have child : BytesAt t (AccountView.dataPtr (other i xs)) c.data := x.child
  have matchKey : readPubkey t (AccountView.dataPtr (other i xs)+10) =
      readPubkey t (AccountView.keyPtr (acc i xs)) ↔ key c 10 = a.account.key :=
    AccountImage.keyEq (AccountImage.asKey child 10 (by omega)) ma
  simp only [OwnerPosition.Authorized,x.info.marker,x.writable,AccountImage.keyEq prog id,
    readLength x.info 157 cs,AccountImage.tagEq child (by omega) 0x3e53b672c047a967,
    matchKey,true_and]
  rfl

theorem initialized {s : SvmState} {i len : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o a c : Raw} {data : Bytes} {t u : SvmState}
    (link : Linked s i xs r o a c len data) (signed : o.signer = true)
    (ok : Owner.requireMargin (signer i xs) (acc i xs) (program i xs len) 6006 s = .ok () t)
    (pos : Owner.requirePosition (acc i xs) (other i xs) (program i xs len) t = .ok () u) :
    Initialized r o a c := by
  have addr := ((marginCheck ..).mp ok).2.1
  obtain ⟨auth,check⟩ := OwnerPosition.accepted _ _ _ _ _ pos
  obtain ⟨w,pr,tag,key⟩ := (header link addr).mp auth
  refine ⟨OwnerMargin.initialized link.first signed ok,w,pr,tag,key,?_⟩
  have x := after link.toInputView addr
  have := x.ready.level
  have := link.room
  rw [link.address t addr]
  exact (OwnerPosition.checked _ _ _ _ _ x.info.address (by omega)).mp ⟨u,check⟩

def parentOK (r : Runtime) (o a : Raw) :=
  Venue.Owner.margin r o a && byte a 78 == 0 && byte a 79 == 0

structure Ready (s u : SvmState) (i : Ptr) (xs : List SerializedAccSpec)
    (a c : Raw) (data : Bytes) : Prop where
  images : OwnerDual.Both u u (parent i xs) (second i xs) a.data c.data
  ix : BytesAt u (message i xs) data
  keep : ∀ x : Ptr, s.stackSp.toNat ≤ x.toNat → u.mem x = s.mem x
  trace : OwnerEvents.traceOf u = OwnerEvents.traceOf s
  level : u.stackSp.toNat + 224 = s.stackSp.toNat

theorem prepared {s : SvmState} {i len : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o a c : Raw} {data : Bytes}
    (link : Linked s i xs r o a c len data) (init : Initialized r o a c) :
    ∃ t u, Ready s u i xs a c data ∧ OwnerEvents.traceOf t = OwnerEvents.traceOf s ∧
      (Owner.requireMargin (signer i xs) (acc i xs) (program i xs len) 6006 s =
        if Venue.Owner.margin r o a then .ok () t else .err 6006 t) ∧
      (Owner.requirePosition (acc i xs) (other i xs) (program i xs len) t =
        if byte a 78 == 0 && byte a 79 == 0 then
          if byte c 8 == 7 && byte c 44 == 0 then .ok () u else .err 6005 u
        else .err 6006 t) := by
  obtain ⟨t,ready,addr,step⟩ := OwnerMargin.prepared link.first init.first 6006
  have x := after link.toInputView addr
  have sp := ready.level
  have room : 120 ≤ t.stackSp.toNat := by have := link.room; omega
  have got := (OwnerPosition.checked _ _ _ _ _ x.info.address room).mpr
    ((link.address t addr).symm.trans init.address)
  obtain ⟨u,check⟩ := got
  obtain ⟨frame,silent⟩ := OwnerPosition.kept room check
  have above : s.stackSp.toNat ≤ (parent i xs).toNat := link.first.aboveM
  have sep := link.apart
  have tail := link.endData
  have ma := keepInput ready.margin (by change _ ≤ (parent i xs).toNat; omega) frame
  have ip := keepInput x.child (by omega) frame
  have ms := link.first.size
  have cs := link.size
  have both := OwnerDual.start ma ip (by rw [ms]; exact sep)
  have head := (OwnerPosition.headerCheck ..).mpr
    ⟨(header link addr).mpr ⟨init.writable,init.program,init.tag,init.parentKey⟩,rfl⟩
  refine ⟨t,u,⟨both,keepInput x.ix (by omega) frame,?_,silent.trans ready.trace,?_⟩,
    ready.trace,step,?_⟩
  · intro k hk
    exact (frame.keep k (by omega)).trans (ready.above.keep k hk)
  · rw [frame.sp,u64_sub_toNat_noWrap (by exact room),show (120:UInt64).toNat = 120 by rfl]
    omega
  · have b78 : t.readU8 (AccountView.dataPtr (acc i xs)+78) = byte a 78 :=
      AccountImage.asByte ready.margin 78 (by omega)
    have b79 : t.readU8 (AccountView.dataPtr (acc i xs)+79) = byte a 79 :=
      AccountImage.asByte ready.margin 79 (by omega)
    have b8 : u.readU8 (AccountView.dataPtr (other i xs)+8) = byte c 8 :=
      AccountImage.asByte ip 8 (by omega)
    have b44 : u.readU8 (AccountView.dataPtr (other i xs)+44) = byte c 44 :=
      AccountImage.asByte ip 44 (by omega)
    rw [OwnerPosition.parts]
    simp only [OwnerPosition.kind,Bind.bind,SolanaM.bind,loadU8,rawLoadU8,
      SolanaM.require,b78,b79]
    by_cases h : (byte a 78 == 0 && byte a 79 == 0) = true
    · simp only [h,ite_true,SolanaM.pure,head,check,OwnerPosition.live,Bind.bind,SolanaM.bind,loadU8,
        rawLoadU8,SolanaM.require,b8,b44]
      by_cases k : (byte c 8 == 7 && byte c 44 == 0) = true <;>
        simp only [k,ite_true] <;> rfl
    · simp only [h]
      rfl

theorem valid {s : SvmState} {i len : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o a c : Raw} {data : Bytes}
    (link : Linked s i xs r o a c len data) (init : Initialized r o a c) :
    Venue.Owner.isolated r o a c = true ↔
      parentOK r o a = true ∧ (byte c 8 == 7 && byte c 44 == 0) = true := by
  simp only [parentOK,OwnerContract.child_iff,OwnerContract.Child,OwnerContract.active_iff,
    Bool.and_eq_true,beq_iff_eq,init.writable,init.program,init.tag,init.parentKey,
    link.size,← show seed a c = Seed.isolated a.account.key (UInt32.ofNat (read c.data 53 4))
      (UInt16.ofNat (read c.data 42 2)) by rfl,init.address,and_true,true_and,and_assoc]

theorem fromHost {r : Runtime} {o a c : Raw} (ok : Venue.Owner.isolated r o a c = true) :
    Initialized r o a c := by
  obtain ⟨⟨sig,w,pr,_,tag,_,_,n,k,addr⟩,_,_,cw,cp,_,ct,_,_,ck,ca⟩ :=
    (OwnerContract.child_iff ..).mp ok
  exact ⟨⟨sig,w,pr,tag,k,addr,n⟩,cw,cp,ct,ck,ca⟩

def run (i len tag : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit :=
  if tag == 0xaa4ea730f1878f3b then
    ((do OwnerRoutes.retire (parent i xs) (second i xs)
         return ()) : SolanaM Unit)
  else
    ((do Owner.check (len >= 17 && tag == 0xbbe8ba5283778020)
         OwnerRoutes.isolated (acc i xs) (other i xs) (message i xs)) : SolanaM Unit)

def call (i len tag : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  Owner.requireMargin (signer i xs) (acc i xs) (program i xs len) 6006
  Owner.requirePosition (acc i xs) (other i xs) (program i xs len)
  Owner.movementArgs (message i xs) len tag
  Owner.clearLeg (second i xs + 53)
  run i len tag xs

structure Request (data : Bytes) (len disc : UInt64) : Prop where
  length : 8 ≤ len
  tag : data.take 8 = encode 8 disc.toNat
  child : (disc == 0x286f73997f1625a5) = false
  other : (disc == 0x5a17523f48bfdf74) = false

theorem route {s : SvmState} {i len : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o a c : Raw} {data : Bytes} {disc : Ptr}
    (link : Linked s i xs r o a c len data) (req : Request data len disc) (signed : o.signer = true) :
    Owner.entry i s = call i len disc xs s := by
  have lt := req.length
  have ix := (AccountImage.tagEq link.ix (by rw [link.length];exact lt) disc).mpr req.tag
  rw [OwnerRoutes.entry link.serialized link.count link.owner (link.signed.mpr signed) lt,ix]
  simp only [OwnerRoutes.select,req.child,req.other,Bool.false_eq_true,ite_false,
    OwnerRoutes.child,call,run]

theorem fromProgram {s : SvmState} {i len : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o a c : Raw} {data : Bytes} {disc : Ptr} {post : SvmState}
    (link : Linked s i xs r o a c len data) (req : Request data len disc)
    (ok : Owner.entry i s = .ok () post) : Initialized r o a c := by
  have signed := link.signed.mp (ownerSigned link.serialized link.count _ ok).2
  rw [route link req signed,call,bind_ok_iff] at ok
  obtain ⟨⟨⟩,t,m,rest⟩ := ok
  obtain ⟨⟨⟩,u,pos,_⟩ := (bind_ok_iff ..).mp rest
  exact initialized link signed m pos

theorem execute {s : SvmState} {i len : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o a c : Raw} {data : Bytes} {disc : Ptr}
    (link : Linked s i xs r o a c len data) (req : Request data len disc)
    (init : Initialized r o a c)
    (decode : ∀ u, Ready s u i xs a c data → Owner.movementArgs (message i xs) len disc u = .ok () u) :
    ∃ t u, Ready s u i xs a c data ∧ OwnerEvents.traceOf t = OwnerEvents.traceOf s ∧
      Owner.entry i s =
        if parentOK r o a then
          if Venue.Owner.isolated r o a c then
            if Venue.Owner.flat c then run i len disc xs u else .err 6012 u
          else .err 6005 u
        else .err 6006 t := by
  obtain ⟨t,u,ready,trace,ma,ip⟩ := prepared link init
  have leg := OwnerClose.flat ready.images.right link.size
  refine ⟨t,u,ready,trace,?_⟩
  rw [route link req init.first.signed]
  simp only [call,Bind.bind,SolanaM.bind,ma,valid link init,parentOK,Bool.and_eq_true]
  cases act : Venue.Owner.margin r o a
  · simp
  simp only [ite_true,ip,Bool.and_eq_true,true_and]
  by_cases kind : (byte a 78 == 0) = true ∧ (byte a 79 == 0) = true
  case neg => simp only [kind,ite_false]
  simp only [kind,ite_true,true_and]
  by_cases active : (byte c 8 == 7) = true ∧ (byte c 44 == 0) = true
  case neg => simp only [active,ite_false]
  simp only [active,true_and,ite_true,decode u ready,leg]
  cases Venue.Owner.flat c <;> rfl

end Program.OwnerThree
