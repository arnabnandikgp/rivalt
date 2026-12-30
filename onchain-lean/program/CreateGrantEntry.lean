import CreateGrant
import CreateSettle

namespace Program.CreateGrantEntry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance CreateBank CreateSingle CreateGrantClock CreateGrant OwnerImage OwnerClock

/-! No assumption of a valid role, caller authority, market linkage,
matching address or sufficient budget. The caller supplies the serialized
images, clock and external lookup and System contracts. -/

abbrev Open (t u w : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (b : UInt8) :=
  Opened t (args u (domainPtr i xs) (marketPtr i xs) (message i xs)) w (payer i xs)
    (dst i xs) (system i xs) (program i xs) (buf u) 5 88 b

def Auth (s t u : SvmState) (i : Ptr) (xs : List SerializedAccSpec) : Prop :=
  root i xs s = .ok () t ∧ listedMarket i xs t = .ok () u

structure Readback (w : SvmState) (g dom m d msg : Ptr) (x : Key) (r : Raw)
    (role : UInt8) (holder : Key) (exp : UInt64) (now : Int) : Prop where
  input : CreateGrantClock.Input w msg role holder exp now
  domain : BytesAt w (AccountView.keyPtr dom) (asBytes x)
  market : BytesAt w (AccountView.dataPtr m+42) (field r 42 4)
  domAbove : w.stackSp.toNat ≤ (AccountView.keyPtr dom).toNat
  idAbove : w.stackSp.toNat ≤ (AccountView.dataPtr m+42).toNat
  dstAbove : w.stackSp.toNat ≤ (AccountView.dataPtr d).toNat
  gAbove : w.stackSp.toNat ≤ (g+ABI.accLamportsOffset).toNat
  dAbove : w.stackSp.toNat ≤ (d+ABI.accLamportsOffset).toNat
  dx : CreateMarginStore.Apart (AccountView.dataPtr d) (AccountView.keyPtr dom) 88 32
  dy : CreateMarginStore.Apart (AccountView.dataPtr d) (msg+9) 88 32
  dm : CreateMarginStore.Apart (AccountView.dataPtr d) (AccountView.dataPtr m+42) 88 4

structure Linked (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (e : Env)
    (a c d m p y : Raw) (role : UInt8) (holder : Key) (exp : UInt64) : Prop where
  serialized : ValidSerializedInput s i xs 49
  count : xs.length = 6
  bytes : BytesAt s (message i xs) (ix role holder exp)
  authority : GovernRoot.Linked s (payer i xs) (cfg i xs) (domainPtr i xs) (program i xs) e a c d
  pre : ∀ t, root i xs s = .ok () t →
    CreateFresh.Linked t (payer i xs) (dst i xs) (system i xs) a p y 0
  market : ∀ t, root i xs s = .ok () t →
    CreateLayoutGuard.Market t (marketPtr i xs) (program i xs) e m
  mapping : ∀ t u, Auth s t u i xs →
    Mapping t (args u (domainPtr i xs) (marketPtr i xs) (message i xs))
      (payer i xs) (dst i xs) (system i xs) (program i xs) (buf u) 5 88 e a p y (seeds d m role holder)
  schedule : ∀ t, root i xs s = .ok () t → t.rent = s.rent
  payerWord : (payer i xs+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr (dst i xs)).toNat
  creditWord : (dst i xs+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr (dst i xs)).toNat
  above : s.stackSp.toNat ≤ (payer i xs+ABI.accLamportsOffset).toNat
  kept : ∀ t u w b, Auth s t u i xs → Open t u w i xs b →
    Readback w (payer i xs) (domainPtr i xs) (marketPtr i xs) (dst i xs) (message i xs)
      d.account.key m role holder exp e.clock.time

variable {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec} {e : Env}
    {a c d m p y : Raw} {role : UInt8} {holder : Key} {exp : UInt64}

theorem parsed (link : Linked s i xs e a c d m p y role holder exp) (post : SvmState) :
    Create.entry i s = .ok () post ↔
      ∃ t u b w, Auth s t u i xs ∧ Open t u w i xs b ∧
        complete (domainPtr i xs) (marketPtr i xs) (dst i xs) (message i xs) b w = .ok () post := by
  have head : s.readU64 (message i xs) = 0xfdec21520f80eada :=
    (AccountImage.tagEq link.bytes (by simp [ix,selector]) _).mpr rfl
  rw [route link.serialized link.count head,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨t,auth,ok⟩
    obtain ⟨u,b,w,check,op,last⟩ := (run (pid := program i xs) (link.pre t auth) _ _ _ post).mp ok
    exact ⟨t,u,b,w,⟨auth,check⟩,op,last⟩
  · rintro ⟨t,u,b,w,⟨auth,check⟩,op,last⟩
    exact ⟨t,auth,(run (link.pre t auth) _ _ _ post).mpr ⟨u,b,w,check,op,last⟩⟩

theorem payerKept (link : Linked s i xs e a c d m p y role holder exp)
    {t : SvmState} (ok : root i xs s = .ok () t) :
    funds t (payer i xs) = funds s (payer i xs) := by
  have frame := (GovernRoot.authority link.authority).frame _ ok
  exact balance (GovernInput.below frame) link.above
    (Nat.le_trans link.payerWord (Nat.le_of_lt (UInt64.toNat_lt _)))

theorem admitted (link : Linked s i xs e a c d m p y role holder exp) (b : UInt8) :
    (∃ t u w, Auth s t u i xs ∧ Open t u w i xs b) ↔
    GovernContract.Root e a c d ∧ Governance.market e d m ∧
      Permitted s (payer i xs) 88 e a p y (seeds d m role holder) b := by
  have proto := GovernRoot.authority link.authority
  have check (t : SvmState) (one : root i xs s = .ok () t) :=
    (marketCheck (d := d) (dom := domainPtr i xs) (link.market t one)
      (GovernInput.keyAfter link.authority.domainImage.info.address (proto.frame t one))).iff
  constructor
  · rintro ⟨t,u,w,auth,h⟩
    have alloc := (allocation (link.mapping t u auth) h).1
    unfold Permitted cost at alloc
    rw [payerKept link auth.1,link.schedule t auth.1] at alloc
    exact ⟨proto.iff.mp ⟨_,auth.1⟩,(check t auth.1).mp ⟨_,auth.2⟩,alloc⟩
  · rintro ⟨r,l,perm⟩
    obtain ⟨t,one⟩ := proto.iff.mpr r
    obtain ⟨u,two⟩ := (check t one).mpr l
    have auth : Auth s t u i xs := ⟨one,two⟩
    have need : Permitted t (payer i xs) 88 e a p y (seeds d m role holder) b := by
      unfold Permitted cost
      rw [payerKept link one,link.schedule t one]
      exact perm
    obtain ⟨w,h⟩ := (admissible (link.mapping t u auth)).mpr need
    exact ⟨t,u,w,auth,h⟩

theorem finished (link : Linked s i xs e a c d m p y role holder exp)
    {t u w : SvmState} {b : UInt8} (auth : Auth s t u i xs) (op : Open t u w i xs b) :
    let action := complete (domainPtr i xs) (marketPtr i xs) (dst i xs) (message i xs) b w
    (¬ eligible role holder exp e.clock.time → action = .err 6001 (stamp w)) ∧
    (eligible role holder exp e.clock.time → ∃ post, action = .ok () post ∧
      StoreImage.Updated (stamp w) post (AccountView.dataPtr (dst i xs))
        (CreateGrantStore.record d.account.key holder (field m 42 4) role b exp)) := by
  have alloc := (allocation (link.mapping t u auth) op).2
  have keep := link.kept t u w b auth op
  obtain ⟨frame,step⟩ := CreateGrantClock.step keep.input
  simp only [complete,Bind.bind,SolanaM.bind,step]
  constructor
  · intro bad
    rw [ite_eq_right bad]
  · intro good
    rw [ite_eq_left good]
    exact CreateGrantStore.written (OwnerScratch.keepInput alloc.zero keep.dstAbove frame)
      (OwnerScratch.keepInput keep.domain keep.domAbove frame)
      (OwnerScratch.keepInput keep.input.holder keep.input.above frame)
      (OwnerScratch.keepInput keep.market keep.idAbove frame) (by simp [field,(link.market t auth.1).size])
      keep.dx keep.dy keep.dm role b exp

def Allowed (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (e : Env)
    (a c d m p y : Raw) (role : UInt8) (holder : Key) (exp : UInt64) :=
  cost s 88 ≤ funds s (payer i xs) ∧
    ∃ out, Creation.dispatch e (ix role holder exp) [a,c,d,m,p,y] = some [a,c,d,m,out,y]

def Effects (s post : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (e : Env)
    (a c d m p y : Raw) (role : UInt8) (holder : Key) (exp : UInt64) : Prop :=
  cost s 88 ≤ funds s (payer i xs) ∧
  funds post (payer i xs) = funds s (payer i xs) - cost s 88 ∧
  funds post (dst i xs) = cost s 88 ∧
  funds post (payer i xs) + funds post (dst i xs) = funds s (payer i xs) ∧
  eligible role holder exp e.clock.time ∧
  ∃ w out, Creation.dispatch e (ix role holder exp) [a,c,d,m,p,y] = some [a,c,d,m,out,y] ∧
    Allocated w (payer i xs) (dst i xs) (program i xs) 88 a.account.key e.runtime.clearing
      (funds s (payer i xs)) (cost s 88) ∧
    StoreImage.Updated (stamp w) post (AccountView.dataPtr (dst i xs)) out.data

theorem committed (link : Linked s i xs e a c d m p y role holder exp) {post : SvmState}
    (ok : Create.entry i s = .ok () post) :
    Effects s post i xs e a c d m p y role holder exp := by
  obtain ⟨t,u,b,w,auth,op,last⟩ := (parsed link post).mp ok
  obtain ⟨proto,market,ready,addr,paid⟩ := (admitted link b).mp ⟨t,u,w,auth,op⟩
  have alloc := (allocation (link.mapping t u auth) op).2
  unfold cost at alloc
  rw [payerKept link auth.1,link.schedule t auth.1] at alloc
  have done := finished link auth op
  have good : eligible role holder exp e.clock.time := by
    apply Classical.byContradiction
    intro bad
    rw [done.1 bad] at last
    contradiction
  obtain ⟨z,step,changes⟩ := done.2 good
  rw [step] at last
  cases last
  have keep := link.kept t u w b auth op
  have frame := (CreateGrantClock.step keep.input).1
  have bound := Nat.le_of_lt (AccountView.dataPtr (dst i xs)).toNat_lt
  have debit := (CreateSettle.unchanged changes _ link.payerWord).trans
    ((balance frame keep.gAbove (Nat.le_trans link.payerWord bound)).trans alloc.debit)
  have credit := (CreateSettle.unchanged changes _ link.creditWord).trans
    ((balance frame keep.dAbove (Nat.le_trans link.creditWord bound)).trans alloc.credit)
  refine ⟨paid,debit,credit,?_,good,w,initialized e d m p role holder exp b,?_,alloc,changes⟩
  · rw [debit,credit]
    exact Nat.sub_add_cancel paid
  · exact (host ..).mpr ⟨proto,market,ready,good,b,addr,rfl⟩

theorem accepted (link : Linked s i xs e a c d m p y role holder exp) :
    (∃ post, Create.entry i s = .ok () post) ↔ Allowed s i xs e a c d m p y role holder exp := by
  constructor
  · rintro ⟨post,ok⟩
    obtain ⟨paid,_,_,_,_,_,out,h,_⟩ := committed link ok
    exact ⟨paid,out,h⟩
  · rintro ⟨paid,out,h⟩
    obtain ⟨proto,market,ready,good,b,addr,_⟩ := (host ..).mp h
    obtain ⟨t,u,w,auth,op⟩ := (admitted link b).mpr ⟨proto,market,ready,addr,paid⟩
    obtain ⟨post,step,_⟩ := (finished link auth op).2 good
    exact ⟨post,(parsed link post).mpr ⟨t,u,b,w,auth,op,step⟩⟩

def Receipt (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (e : Env)
    (a c d m p y : Raw) (role : UInt8) (holder : Key) (exp : UInt64) (step : SvmStep Unit) : Prop :=
  match step with
  | .err _ _ => ¬ Allowed s i xs e a c d m p y role holder exp ∧ OwnerReceipt.visible s step = s
  | .ok _ post => Effects s post i xs e a c d m p y role holder exp

theorem receipt (link : Linked s i xs e a c d m p y role holder exp) :
    Receipt s i xs e a c d m p y role holder exp (Create.entry i s) := by
  cases step : Create.entry i s with
  | ok v post => cases v;exact committed link step
  | err code t =>
    refine ⟨?_,rfl⟩
    intro h
    obtain ⟨post,ok⟩ := (accepted link).mpr h
    rw [step] at ok
    contradiction

end Program.CreateGrantEntry
