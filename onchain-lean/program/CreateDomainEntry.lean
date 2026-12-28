import CreateDomainWrite
import Venue.Custody

namespace Program.CreateDomainEntry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance CreateBank CreateDomainHost CreateDomainStore CreateDomainFlow CreateDomainRoute CreateDomainWrite

/-! Bind the three initialized accounts to the serialized instruction.
Rent paid in lamports is separate from the SPL balance and from the
active, posted fee and settlement allocations. -/

def EmptyShard (vault ledger : Bytes) :=
  Wire.read ledger 42 2 = 0 ∧ Wire.read ledger 44 8 = 0 ∧ Wire.read ledger 52 8 = 0 ∧
  Wire.read ledger 60 8 = 0 ∧ Wire.read ledger 68 8 = 0 ∧ Wire.read vault 64 8 = 0 ∧
  Custody.backed ⟨0,UInt64.ofNat (Wire.read ledger 44 8),UInt64.ofNat (Wire.read ledger 52 8),
    UInt64.ofNat (Wire.read ledger 60 8),UInt64.ofNat (Wire.read vault 64 8)⟩ = true

theorem initial (m a d : Key) (b : UInt8) : EmptyShard (physical m a) (cash d b) := by
  have left : (cash d b).drop 42 = Creation.zeros 34 := by
    rw [cash,← List.append_assoc,List.drop_left' (by simp [asBytes,width])]
  have right : (physical m a).drop 64 = Creation.zeros 44 ++ [1] ++ Creation.zeros 56 := by
    rw [physical,List.append_assoc _ (Creation.zeros 44),List.append_assoc _ _ (Creation.zeros 56),
      List.drop_left' (by simp [asBytes,width])]
  have tail (n : Nat) : (cash d b).drop (42+n) = (Creation.zeros 34).drop n := by
    rw [← List.drop_drop,left]
  unfold EmptyShard Wire.read
  rw [left,right,tail 2,tail 10,tail 18,tail 26]
  decide

structure Linked (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (x : Slots) (e : Env)
    (o c m d a p l k y : Raw) (id : UInt16) : Prop where
  serialized : ValidSerializedInput s i xs 10
  count : xs.length = 9
  layout : slots i xs = x
  bytes : OwnerImage.BytesAt s (OwnerPair.message i xs) (ix id)
  cfg : CreateLayoutGuard.Protocol s x.g x.cfg x.pid e o c
  above : s.stackSp.toNat ≤ (x.g+ABI.accLamportsOffset).toNat
  room : (x.g+ABI.accLamportsOffset).toNat+8 ≤ 2^64
  schedule : ∀ t, root x s = .ok () t → t.rent = s.rent
  mapping : ∀ t, root x s = .ok () t → Context t x e o m d a p l k y id
  kept : ∀ t u v w z db ab vb lb, root x s = .ok () t → Trace t u v w z x db ab vb lb →
    Kept u w z x ∧ Readback z x m d p id

variable {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec} {x : Slots} {e : Env}
    {o c m d a p l k y : Raw} {id : UInt16}

theorem parsed (link : Linked s i xs x e o c m d a p l k y id) (post : SvmState) :
    Create.entry i s = .ok () post ↔
    ∃ t db u ab v vb w lb z, root x s = .ok () t ∧ Trace t u v w z x db ab vb lb ∧
      complete x db ab vb lb z = .ok () post := by
  have head : s.readU64 (OwnerPair.message i xs) = 0xa5dbea3ff765b77c :=
    (AccountImage.tagEq link.bytes (by simp [ix,tag]) _).mpr rfl
  rw [route link.serialized link.count head,link.layout,CreateDomainRoute.run]

theorem payerKept (link : Linked s i xs x e o c m d a p l k y id)
    {t : SvmState} (ok : root x s = .ok () t) :
    funds t x.g = funds s x.g :=
  CreateGrantClock.balance (GovernInput.below ((CreateLayoutGuard.protocol link.cfg).frame _ ok))
    link.above link.room

def Allowed (s : SvmState) (x : Slots) (e : Env) (o c m d a p l k y : Raw) (id : UInt16) :=
  total s ≤ funds s x.g ∧ ∃ dom v cashOut,
    Creation.dispatch e (ix id) [o,c,m,d,a,p,l,k,y] = some [o,c,m,dom,a,v,cashOut,k,y]

def Effects (s post : SvmState) (x : Slots) (e : Env) (o c m d a p l k y : Raw) (id : UInt16) :=
  total s ≤ funds s x.g ∧ funds post x.g = funds s x.g - total s ∧
  funds post x.d = cost s 82 ∧ funds post x.v = cost s 165 ∧ funds post x.l = cost s 76 ∧
  funds post x.g + funds post x.d + funds post x.v + funds post x.l = funds s x.g ∧
  ∃ t u v w z db ab vb lb dom vaultOut cashOut, root x s = .ok () t ∧
    Trace t u v w z x db ab vb lb ∧ Allocations t u v w z x e o m a vb ∧
    Creation.dispatch e (ix id) [o,c,m,d,a,p,l,k,y] = some [o,c,m,dom,a,vaultOut,cashOut,k,y] ∧
    Saved z post x dom.data vaultOut.data cashOut.data ∧ EmptyShard vaultOut.data cashOut.data

theorem committed (link : Linked s i xs x e o c m d a p l k y id) {post : SvmState}
    (ok : Create.entry i s = .ok () post) : Effects s post x e o c m d a p l k y id := by
  obtain ⟨t,db,u,ab,v,vb,w,lb,z,auth,op,last⟩ := (parsed link post).mp ok
  have admin := (CreateLayoutGuard.protocol link.cfg).iff.mp ⟨t,auth⟩
  obtain ⟨⟨rd,rp,rl,tok,addr,budget⟩,alloc⟩ := paid (link.mapping t auth) op
  obtain ⟨keep,h⟩ := link.kept t u v w z db ab vb lb auth op
  obtain ⟨invalid,other,done⟩ := finish h tok.2.2.2 keep alloc db ab lb
  have good : CreateDomainGate.allowed m := by
    apply Classical.byContradiction
    intro bad
    rw [invalid bad] at last
    contradiction
  have valid : id = 0 := by
    apply Classical.byContradiction
    intro bad
    rw [other good bad] at last
    contradiction
  obtain ⟨out,step,saved⟩ := done good valid
  rw [step] at last
  cases last
  have schedule (n : Ptr) : cost t n = cost s n := by unfold cost;rw [link.schedule t auth]
  have price : total t = total s := by unfold total;rw [schedule,schedule,schedule]
  have g := saved.payer.trans alloc.debit
  rw [price,payerKept link auth] at budget g
  have cd := saved.domain.trans (keep.domain.trans (alloc.domain.credit.trans (schedule 82)))
  have cv := saved.vault.trans (keep.vault.trans (alloc.vaultCredit.trans (schedule 165)))
  have cl := saved.ledger.trans (alloc.ledger.credit.trans (schedule 76))
  refine ⟨budget,g,cd,cv,cl,?_,t,u,v,w,z,db,ab,vb,lb,
    initialized e.runtime.clearing d (config m.account.key p.account.key db vb ab),
    initialized e.runtime.token p (physical m.account.key a.account.key),
    initialized e.runtime.clearing l (cash d.account.key lb),
    auth,op,alloc,?_,saved,initial ..⟩
  · rw [g,cd,cv,cl]
    unfold total at *
    omega
  · exact (host ..).mpr ⟨admin,rd,rp,rl,tok,good,valid,db,ab,vb,lb,addr,rfl,rfl,rfl⟩

theorem accepted (link : Linked s i xs x e o c m d a p l k y id) :
    (∃ post, Create.entry i s = .ok () post) ↔ Allowed s x e o c m d a p l k y id := by
  constructor
  · rintro ⟨post,ok⟩
    obtain ⟨can,_,_,_,_,_,_,_,_,_,_,_,_,_,_,dom,token,ledger,_,_,_,call,_⟩ := committed link ok
    exact ⟨can,dom,token,ledger,call⟩
  · rintro ⟨can,dom,token,ledger,call⟩
    obtain ⟨admin,rd,rp,rl,tok,good,valid,db,ab,vb,lb,addr,_⟩ := (host ..).mp call
    obtain ⟨t,auth⟩ := (CreateLayoutGuard.protocol link.cfg).iff.mpr admin
    have budget : total t ≤ funds t x.g := by
      unfold total cost
      rw [link.schedule t auth,payerKept link auth]
      exact can
    have ctx := link.mapping t auth
    obtain ⟨u,v,w,z,op⟩ := funded (db := db) (ab := ab) (vb := vb) (lb := lb)
      ctx good ⟨rd,rp,rl,tok,addr,budget⟩
    obtain ⟨keep,h⟩ := link.kept t u v w z db ab vb lb auth op
    obtain ⟨post,last,_⟩ := (finish h tok.2.2.2 keep (paid ctx op).2 db ab lb).2.2 good valid
    exact ⟨post,(parsed link post).mpr ⟨t,db,u,ab,v,vb,w,lb,z,auth,op,last⟩⟩

def Receipt (s : SvmState) (x : Slots) (e : Env) (o c m d a p l k y : Raw)
    (id : UInt16) (step : SvmStep Unit) : Prop :=
  match step with
  | .err _ _ => ¬ Allowed s x e o c m d a p l k y id ∧ OwnerReceipt.visible s step = s
  | .ok _ post => Effects s post x e o c m d a p l k y id

theorem receipt (link : Linked s i xs x e o c m d a p l k y id) :
    Receipt s x e o c m d a p l k y id (Create.entry i s) := by
  cases step : Create.entry i s with
  | ok v post => cases v;exact committed link step
  | err code t =>
    refine ⟨?_,rfl⟩
    intro h
    obtain ⟨post,ok⟩ := (accepted link).mpr h
    rw [step] at ok
    contradiction

end Program.CreateDomainEntry
