import CreateDomainToken

namespace Program.CreateDomainLookup
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance CreateBank AccountImage CreateDomainHost

/-! The clearing program derives the vault, but the System instruction
assigns it to the Token Program. Keep the two pointers separate. -/

abbrev buf (s : SvmState) := s.stackSp-160

structure Lookup (args : SvmState) (dst pid p n : Ptr) (e : Env) (a : Raw)
    (seeds : List Bytes) : Prop where
  room : p.toNat + 160 ≤ 2^64
  small : n ≤ 5
  derives : e.derive seeds = CreateFind.result p (CreateFind.lookup args p n pid)
  image : ∀ u, CreateFind.lookup args p n pid = .ok 0 u → KeyAt u (AccountView.keyPtr dst) a.account.key

theorem address {args : SvmState} {dst pid p n : Ptr} {e : Env} {a : Raw} {seeds : List Bytes}
    (h : Lookup args dst pid p n e a seeds) (b : UInt8) :
    (∃ t, Create.find dst pid p n args = .ok b t) ↔
      e.derive seeds = some (a.account.key,b) := by
  rw [h.derives]
  constructor
  · rintro ⟨t,ok⟩
    exact ((CreateFind.returned h.room h.small h.image b t).mp ok).1
  · intro ok
    have witness : ∃ u, CreateFind.lookup args p n pid = .ok 0 u := by
      cases eq : CreateFind.lookup args p n pid with
      | err => rw [eq,CreateFind.result] at ok;contradiction
      | ok rc u =>
        rw [eq,CreateFind.result] at ok
        split at ok
        · next zero => exact ⟨u,by rw [zero]⟩
        · contradiction
    obtain ⟨u,call⟩ := witness
    exact ⟨_,(CreateFind.returned h.room h.small h.image b _).mpr ⟨ok,u,call,rfl⟩⟩

def domArgs (s : SvmState) (msg : Ptr) :=
  let p := buf s
  let t := {s with stackSp := p}
  let u := OwnerScratch.pair (t.writeU64 (p+145) 0x6e69616d6f64) p 0 (p+145) 6
  OwnerScratch.pair u p 16 (msg+8) 2

def cashArgs (s : SvmState) (msg : Ptr) :=
  let p := buf s
  let t := {s with stackSp := p}
  let u := (t.writeU32 (p+145) 0x68736163).writeU16 (p+158) 0
  let u := OwnerScratch.pair u p 0 (p+145) 4
  let u := OwnerScratch.pair u p 16 (msg+8) 2
  OwnerScratch.pair u p 32 (p+158) 2

def authArgs (s : SvmState) (msg : Ptr) :=
  let p := buf s
  let t := {s with stackSp := p}
  let u := ((t.writeU64 (p+145) 0x75615f746c756176).writeU16 (p+153) 0x6874).writeU16 (p+158) 0
  let u := OwnerScratch.pair u p 0 (p+145) 10
  let u := OwnerScratch.pair u p 16 (msg+8) 2
  OwnerScratch.pair u p 32 (p+158) 2

def vaultArgs (s : SvmState) (mint msg : Ptr) :=
  let p := buf s
  let t := {s with stackSp := p}
  let u := (t.writeU64 (p+145) 0x746c756176).writeU16 (p+158) 0
  let u := OwnerScratch.pair u p 0 (p+145) 5
  let u := OwnerScratch.pair u p 16 (msg+8) 2
  let u := OwnerScratch.pair u p 32 (p+158) 2
  OwnerScratch.pair u p 48 (AccountView.keyPtr mint) 32

theorem auth {s : SvmState} {a pid msg : Ptr} {e : Env} {key : Raw} {id : UInt16}
    (marker : s.mem a = ABI.nonDupMarker)
    (mapped : Lookup (authArgs s msg) a pid (buf s) 3 e key (authSeeds id)) (b : UInt8) :
    (∃ t, Create.vaultAuthority a pid msg s = .ok b t) ↔
      e.derive (authSeeds id) = some (key.account.key,b) := by
  have dup : requireNonDup a Err.invalidAccountData s = .ok () s := (requireNonDup_ok_iff ..).mpr ⟨marker,rfl⟩
  have alloc : stackAlloc 160 s = .ok (buf s) {s with stackSp := buf s} := rfl
  rw [← address mapped b]
  simp only [Create.vaultAuthority,Bind.bind,SolanaM.bind,dup,alloc,Owner.seed,storeU64,
    storeU16,rawStoreU64,rawStoreU16,authArgs,OwnerScratch.pair]

theorem domStep {s t : SvmState} {g d sys pid msg : Ptr} {o dst y : Raw} {b : UInt8}
    (h : CreateFresh.Linked s g d sys o dst y 0) :
    Create.domainAccount g d sys pid msg s = .ok b t ↔
    CreateSingle.Opened s (domArgs s msg) t g d sys pid (buf s) 2 82 b := by
  have step : Create.domainAccount g d sys pid msg s =
      (Create.fresh g d sys >>= fun _ => fun u =>
        (Create.find d pid (buf u) 2 >>= fun bump =>
          Create.invoke g d sys pid 82 (buf u) >>= fun _ => pure bump) (domArgs u msg)) s := by
    simp only [Create.domainAccount,Bind.bind,SolanaM.bind,domArgs,OwnerScratch.pair]
    cases Create.fresh g d sys s <;> rfl
  rw [step,bind_ok_iff,OwnerContext.one]
  conv => lhs; simp only [CreateFresh.fresh h,and_assoc,exists_and_left,exists_eq_left]
  simp only [CreateSingle.Opened,CreateFresh.fresh h,bind_ok_iff,OwnerContext.one,pure_ok_iff]
  constructor
  · rintro ⟨ready,x,u,find,v,call,rfl,rfl⟩
    exact ⟨⟨ready,trivial⟩,_,find,call⟩
  · rintro ⟨⟨ready,_⟩,u,find,call⟩
    exact ⟨ready,_,_,find,_,call,rfl,rfl⟩

theorem cashStep {s t : SvmState} {g d sys pid msg : Ptr} {o dst y : Raw} {b : UInt8}
    (h : CreateFresh.Linked s g d sys o dst y 0) :
    Create.cashAccount g d sys pid msg s = .ok b t ↔
    CreateSingle.Opened s (cashArgs s msg) t g d sys pid (buf s) 3 76 b := by
  have step : Create.cashAccount g d sys pid msg s =
      (Create.fresh g d sys >>= fun _ => fun u =>
        (Create.find d pid (buf u) 3 >>= fun bump =>
          Create.invoke g d sys pid 76 (buf u) >>= fun _ => pure bump) (cashArgs u msg)) s := by
    simp only [Create.cashAccount,Bind.bind,SolanaM.bind,cashArgs,OwnerScratch.pair]
    cases Create.fresh g d sys s <;> rfl
  rw [step,bind_ok_iff,OwnerContext.one]
  conv => lhs; simp only [CreateFresh.fresh h,and_assoc,exists_and_left,exists_eq_left]
  simp only [CreateSingle.Opened,CreateFresh.fresh h,bind_ok_iff,OwnerContext.one,pure_ok_iff]
  constructor
  · rintro ⟨ready,x,u,find,v,call,rfl,rfl⟩
    exact ⟨⟨ready,trivial⟩,_,find,call⟩
  · rintro ⟨⟨ready,_⟩,u,find,call⟩
    exact ⟨ready,_,_,find,_,call,rfl,rfl⟩

end Program.CreateDomainLookup
