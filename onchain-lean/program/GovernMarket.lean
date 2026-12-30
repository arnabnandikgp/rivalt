import GovernRoot

namespace Program.GovernMarket
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents
open OwnerAdmission (Meta storedAfter metaAfter)
open GovernInput GovernCheck GovernLookup

/-! The state address reuses the market's scratch buffer and market ID.
Only the tag and bump descriptor change before the second lookup. -/

def head (owner acc pid n tag : Ptr) (code : UInt64 := 6004) : SolanaM Unit := do
  Govern.record acc pid n tag code
  requireWritable acc
  requireKeyEq (AccountView.dataPtr acc+10) (AccountView.keyPtr owner)

theorem checked (code : UInt64) {s : SvmState} {owner acc pid n tag : Ptr} {e : Env} {a : Raw} {k : Key}
    (im : Image s acc a) (id : Address.Stored s pid e.runtime.clearing)
    (stored : Address.Stored s (AccountView.keyPtr owner) k)
    (size : a.data.length = n.toNat) (room : 42 ≤ a.data.length) (t : SvmState) :
    head owner acc pid n tag code s = .ok () t ↔
      (Header e a n tag ∧ a.account.writable = true ∧ key a 10 = k) ∧ t = s := by
  have header := fun t => GovernInput.record (e := e) (t := t) im id n tag size (by omega) code
  have same : readPubkey s (AccountView.dataPtr acc+10) = readPubkey s (AccountView.keyPtr owner) ↔
      key a 10 = k := GovernInput.linked im stored 10 room
  simp only [head,bind_ok_iff,OwnerContext.one,requireWritable_ok_iff,requireKeyEq_ok_iff]
  constructor
  · rintro ⟨u,first,v,second,last⟩
    obtain ⟨h,rfl⟩ := (header _).mp first
    obtain ⟨w,rfl⟩ := second
    exact ⟨⟨h,im.writable.mp w,same.mp last.1⟩,last.2⟩
  · rintro ⟨⟨h,w,key⟩,rfl⟩
    exact ⟨_,(header _).mpr ⟨h,rfl⟩,_,⟨im.writable.mpr w,rfl⟩,same.mpr key,rfl⟩

def stateArgs (t : SvmState) (buf st : Ptr) :=
  pair (t.writeU64 (buf+48) 0x65746174736d) buf 32 (AccountView.dataPtr st+9) 1

def stateKey (buf st pid : Ptr) : SolanaM Unit := do
  storeU64 buf 48 0x65746174736d
  Owner.seed buf 32 (AccountView.dataPtr st+9) 1
  Govern.checkAddress st pid buf 3 (buf+56)

def stateResult (t : SvmState) (buf st pid : Ptr) :=
  target (stateArgs t buf st) buf 3 pid 56

abbrev first (d m pid : Ptr) := head d m pid 83 0x9ac6e30037d5bedb
abbrev second (m st pid code : Ptr) := head m st pid 51 0xc2a4605fd77b7d00 code

def rest (m st pid code : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 88
  storeU64 buf 48 0x74656b72616d
  Owner.seed buf 0 (buf+48) 6
  Owner.seed buf 16 (AccountView.dataPtr m+42) 4
  Owner.seed buf 32 (AccountView.dataPtr m+9) 1
  Govern.checkAddress m pid buf 3 (buf+56)
  second m st pid code
  stateKey buf st pid

theorem parts (d m st pid code : Ptr) :
    Govern.marketState d m st pid code =
    (first d m pid >>= fun _ => rest m st pid code) := by
  simp only [first,head,GovernRole.assoc]
  unfold rest second head
  simp only [GovernRole.assoc]
  rfl

theorem tailStep (s : SvmState) (m st pid code : Ptr) :
    rest m st pid code s = (do
      marketKey m pid
      second m st pid code
      stateKey (s.stackSp-88) st pid : SolanaM Unit) s := by
  have alloc (f : Ptr → SolanaM Unit) :
      (stackAlloc 88 >>= f) s = f (s.stackSp-88) {s with stackSp := s.stackSp-88} := rfl
  simp only [rest,marketKey,GovernRole.assoc,alloc]

structure Linked (s : SvmState) (d m st pid : Ptr) (e : Env) (dom market state : Raw) : Prop where
  room : 88 ≤ s.stackSp.toNat
  id : Address.Stored s pid e.runtime.clearing
  domainKey : Address.Stored s (AccountView.keyPtr d) dom.account.key
  terms : Image s m market
  status : Image s st state
  ms : market.data.length = 83
  ss : state.data.length = 51
  marketKeyMatch : Derives e market [[109,97,114,107,101,116],field market 42 4]
    (marketResult s m pid)
  stateKeyMatch : ∀ t, marketKey m pid s = .ok () t →
    Derives e state [[109,115,116,97,116,101],field market 42 4]
      (stateResult t (s.stackSp-88) st pid)

theorem reused {s : SvmState} {d m st pid : Ptr} {e : Env} {dom market state : Raw} {t : SvmState}
    (link : Linked s d m st pid e dom market state) (ok : marketKey m pid s = .ok () t)
    (frame : Frame s t 88) :
    Spec s (stateKey (s.stackSp-88) st pid t) 88
      (e.derive [[109,115,116,97,116,101],field market 42 4] =
        some (state.account.key,byte state 9)) := by
  let buf := s.stackSp-88
  have lev := frame.level
  have room : buf.toNat+88 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact link.room),show (88:Ptr).toNat = 88 by rfl]
    omega
  have pre : Below s t buf := ⟨UInt64.toNat_inj.mp (by omega),frame.keep⟩
  have name := writeWord pre 48 0x65746174736d (by change buf.toNat+48+8 ≤ _;omega)
  have args := writePair name 32 (AccountView.dataPtr st+9) 1 (by change buf.toNat+32+16 ≤ _;omega)
  have silent : traceOf (stateArgs t buf st) = traceOf s := frame.trace
  exact address (count := 3) (pid := pid) (off := 56) link.status args
    (by change buf.toNat+56+32 ≤ _;omega) room silent (link.stateKeyMatch t ok)

theorem pair (code : UInt64) {s : SvmState} {d m st pid : Ptr} {e : Env} {dom market state : Raw}
    (link : Linked s d m st pid e dom market state) :
    Spec s (Govern.marketState d m st pid code s) 88 (GovernContract.Pair e dom market state) := by
  have front := checked 6004 (e := e) (n := 83) (tag := 0x9ac6e30037d5bedb)
    link.terms link.id link.domainKey link.ms (by rw [link.ms];decide)
  have main := GovernLookup.market link.terms link.room link.marketKeyMatch
  have back (t : SvmState) (f : Frame s t 88) :=
    checked code (e := e) (n := 51) (tag := 0xc2a4605fd77b7d00)
      (after link.status f) (keyAfter link.id f) (keyAfter link.terms.info.address f)
      link.ss (by rw [link.ss];decide)
  rw [parts]
  constructor
  · constructor
    · rintro ⟨u,ok⟩
      obtain ⟨⟨⟩,_,pre,tail⟩ := (bind_ok_iff ..).mp ok
      obtain ⟨⟨mh,mw,mk⟩,rfl⟩ := (front _).mp pre
      rw [tailStep,bind_ok_iff] at tail
      obtain ⟨⟨⟩,t,key,rest⟩ := tail
      obtain ⟨⟨⟩,_,head,last⟩ := (bind_ok_iff ..).mp rest
      have frame := main.frame t key
      obtain ⟨⟨sh,sw,sk⟩,rfl⟩ := (back t frame _).mp head
      have mkey := main.iff.mp ⟨_,key⟩
      have skey := (reused link key frame).iff.mp ⟨u,last⟩
      exact ⟨mw,sw,mk,sk,⟨mh.1,mh.2.1,mh.2.2.1,mh.2.2.2.1,mh.2.2.2.2,mkey⟩,
        ⟨sh.1,sh.2.1,sh.2.2.1,sh.2.2.2.1,sh.2.2.2.2,skey⟩⟩
    · rintro ⟨mw,sw,mk,sk,⟨mp,me,ml,mt,mv,ma⟩,⟨sp,se,sl,stag,sv,sa⟩⟩
      obtain ⟨t,key⟩ := main.iff.mpr ma
      have frame := main.frame t key
      obtain ⟨u,last⟩ := (reused link key frame).iff.mpr sa
      refine ⟨u,(bind_ok_iff ..).mpr ⟨(),s,(front _).mpr
        ⟨⟨⟨mp,me,ml,mt,mv⟩,mw,mk⟩,rfl⟩,?_⟩⟩
      rw [tailStep]
      exact (bind_ok_iff ..).mpr ⟨(),t,key,(bind_ok_iff ..).mpr
        ⟨(),t,(back t frame _).mpr ⟨⟨⟨sp,se,sl,stag,sv⟩,sw,sk⟩,rfl⟩,last⟩⟩
  · intro u ok
    obtain ⟨⟨⟩,_,pre,tail⟩ := (bind_ok_iff ..).mp ok
    obtain ⟨_,rfl⟩ := (front _).mp pre
    rw [tailStep,bind_ok_iff] at tail
    obtain ⟨⟨⟩,t,key,rest⟩ := tail
    obtain ⟨⟨⟩,_,head,last⟩ := (bind_ok_iff ..).mp rest
    have frame := main.frame t key
    obtain ⟨_,rfl⟩ := (back t frame _).mp head
    exact (reused link key frame).frame u last

end Program.GovernMarket
