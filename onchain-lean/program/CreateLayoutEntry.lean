import CreateLayout
import CreateSettle

namespace Program.CreateLayoutEntry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance CreateBank CreateSingle CreateLayoutGuard CreateLayoutStore CreateLayout OwnerImage

/-! The input and System contract cover the actual account and
instruction regions. Neither acceptance nor the numeric limits are premises. -/

abbrev Open (s u w : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (b : UInt8) :=
  Opened s (args u (marketPtr i xs)) w (payer i xs) (dst i xs) (system i xs)
    (program i xs) (buf u) 2 64 b

def Auth (s u : SvmState) (i : Ptr) (xs : List SerializedAccSpec) : Prop :=
  ∃ t, root i xs s = .ok () t ∧ listedMarket i xs t = .ok () u

structure Readback (w : SvmState) (g m d msg : Ptr) (market : Raw)
    (tick cap : UInt64) (shards : UInt16) : Prop where
  payload : BytesAt w (AccountView.dataPtr m+10) (field market 10 36)
  input : BytesAt w (msg+8) (terms tick shards cap)
  left : CreateMarginStore.Apart (AccountView.dataPtr d) (AccountView.dataPtr m+10) 64 36
  right : CreateMarginStore.Apart (AccountView.dataPtr d) (msg+8) 64 18
  debit : (g+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr d).toNat
  credit : (d+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.dataPtr d).toNat

structure Linked (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (e : Env)
    (a c m p y : Raw) (tick cap : UInt64) (shards : UInt16) : Prop where
  serialized : ValidSerializedInput s i xs 26
  count : xs.length = 5
  bytes : BytesAt s (message i xs) (ix tick shards cap)
  pre : CreateFresh.Linked s (payer i xs) (dst i xs) (system i xs) a p y 0
  protocol : Protocol s (payer i xs) (cfg i xs) (program i xs) e a c
  market : ∀ t, root i xs s = .ok () t → Market t (marketPtr i xs) (program i xs) e m
  mapping : ∀ u, Auth s u i xs →
    Mapping s (args u (marketPtr i xs)) (payer i xs) (dst i xs) (system i xs) (program i xs)
      (buf u) 2 64 e a p y (seeds m)
  kept : ∀ u w b, Auth s u i xs → Open s u w i xs b →
    Readback w (payer i xs) (marketPtr i xs) (dst i xs) (message i xs) m tick cap shards

variable {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec} {e : Env}
    {a c m p y : Raw} {tick cap : UInt64} {shards : UInt16}

theorem parsed (link : Linked s i xs e a c m p y tick cap shards) (post : SvmState) :
    Create.entry i s = .ok () post ↔
      ∃ u b w, Auth s u i xs ∧ Open s u w i xs b ∧
        complete (marketPtr i xs) (dst i xs) (message i xs) b w = .ok () post := by
  have head : s.readU64 (message i xs) = 0x54227b0d47555301 :=
    (AccountImage.tagEq link.bytes (by simp [ix,tag]) _).mpr rfl
  rw [route link.serialized link.count head,issue,parts,bind_ok_iff,OwnerContext.one]
  conv => lhs; simp only [CreateFresh.fresh link.pre,and_assoc,exists_and_left,exists_eq_left]
  simp only [bind_ok_iff,setupStep,pure_ok_iff,OwnerContext.one,Open,Opened,
    CreateFresh.fresh link.pre]
  constructor
  · rintro ⟨ready,t,key,u,check,_,v,⟨b,z,ok,rfl,rfl⟩,w,call,last⟩
    exact ⟨u,b,w,⟨t,key,check⟩,⟨⟨ready,trivial⟩,_,ok,call⟩,last⟩
  · rintro ⟨u,b,w,⟨t,key,check⟩,⟨⟨ready,_⟩,v,ok,call⟩,last⟩
    exact ⟨ready,t,key,u,check,_,_,⟨b,v,ok,rfl,rfl⟩,w,call,last⟩

theorem admitted (link : Linked s i xs e a c m p y tick cap shards) (b : UInt8) :
    (∃ u w, Auth s u i xs ∧ Open s u w i xs b) ↔
    Root e a c ∧ Listed e m ∧ Permitted s (payer i xs) 64 e a p y (seeds m) b := by
  have proto := (protocol link.protocol).iff
  constructor
  · rintro ⟨u,w,auth,h⟩
    have alloc := (allocation (link.mapping u auth) h).1
    obtain ⟨t,one,two⟩ := auth
    exact ⟨proto.mp ⟨_,one⟩,(listed (link.market t one)).iff.mp ⟨_,two⟩,alloc⟩
  · rintro ⟨r,l,perm⟩
    obtain ⟨t,one⟩ := proto.mpr r
    obtain ⟨u,two⟩ := (listed (link.market t one)).iff.mpr l
    have auth : Auth s u i xs := ⟨t,one,two⟩
    obtain ⟨w,h⟩ := (admissible (link.mapping u auth)).mpr perm
    exact ⟨u,w,auth,h⟩

theorem finished (link : Linked s i xs e a c m p y tick cap shards)
    {u w : SvmState} {b : UInt8} (auth : Auth s u i xs) (op : Open s u w i xs b) :
    let action := complete (marketPtr i xs) (dst i xs) (message i xs) b w
    (¬ limits tick shards cap → action = .err 6021 w) ∧
    (limits tick shards cap → ∃ post, action = .ok () post ∧
      StoreImage.Updated w post (AccountView.dataPtr (dst i xs))
        (CreateLayoutStore.record (field m 10 36) (terms tick shards cap) b)) := by
  have alloc := (allocation (link.mapping u auth) op).2
  have keep := link.kept u w b auth op
  obtain ⟨t,one,_⟩ := auth
  have len := (link.market t one).size
  simp only [complete,Bind.bind,SolanaM.bind,CreateLayoutStore.step keep.input]
  constructor
  · intro bad
    rw [ite_eq_right bad]
  · intro good
    rw [ite_eq_left good]
    exact written alloc.zero keep.payload keep.input (by simp [field,len]) (size ..)
      keep.left keep.right b

def Allowed (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (e : Env)
    (a c m p y : Raw) (tick cap : UInt64) (shards : UInt16) :=
  cost s 64 ≤ funds s (payer i xs) ∧
    ∃ out, Creation.dispatch e (ix tick shards cap) [a,c,m,p,y] = some [a,c,m,out,y]

def Effects (s post : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (e : Env)
    (a c m p y : Raw) (tick cap : UInt64) (shards : UInt16) : Prop :=
  cost s 64 ≤ funds s (payer i xs) ∧
  funds post (payer i xs) = funds s (payer i xs) - cost s 64 ∧
  funds post (dst i xs) = cost s 64 ∧
  funds post (payer i xs) + funds post (dst i xs) = funds s (payer i xs) ∧
  limits tick shards cap ∧ (∃ k : Nat, k ≤ 5 ∧ shards.toNat = 2^k) ∧
  ∃ w out, Creation.dispatch e (ix tick shards cap) [a,c,m,p,y] = some [a,c,m,out,y] ∧
    Allocated w (payer i xs) (dst i xs) (program i xs) 64 a.account.key e.runtime.clearing
      (funds s (payer i xs)) (cost s 64) ∧
    StoreImage.Updated w post (AccountView.dataPtr (dst i xs)) out.data

theorem committed (link : Linked s i xs e a c m p y tick cap shards) {post : SvmState}
    (ok : Create.entry i s = .ok () post) :
    Effects s post i xs e a c m p y tick cap shards := by
  obtain ⟨u,b,w,auth,op,last⟩ := (parsed link post).mp ok
  obtain ⟨proto,market,ready,addr,paid⟩ := (admitted link b).mp ⟨u,w,auth,op⟩
  have alloc := (allocation (link.mapping u auth) op).2
  have done := finished link auth op
  have good : limits tick shards cap := by
    apply Classical.byContradiction
    intro bad
    rw [done.1 bad] at last
    contradiction
  obtain ⟨t,step,changes⟩ := done.2 good
  rw [step] at last
  cases last
  have keep := link.kept u w b auth op
  have debit := (CreateSettle.unchanged changes _ keep.debit).trans alloc.debit
  have credit := (CreateSettle.unchanged changes _ keep.credit).trans alloc.credit
  refine ⟨paid,debit,credit,?_,good,(Creation.layoutSizing _).mp good.2.2.1,w,
    initialized e m p tick shards cap b,?_,alloc,changes⟩
  · rw [debit,credit]
    exact Nat.sub_add_cancel paid
  · exact (host ..).mpr ⟨ready,proto,market,good,b,addr,rfl⟩

theorem accepted (link : Linked s i xs e a c m p y tick cap shards) :
    (∃ post, Create.entry i s = .ok () post) ↔ Allowed s i xs e a c m p y tick cap shards := by
  constructor
  · rintro ⟨post,ok⟩
    obtain ⟨paid,_,_,_,_,_,_,out,h,_⟩ := committed link ok
    exact ⟨paid,out,h⟩
  · rintro ⟨paid,out,h⟩
    obtain ⟨ready,proto,market,good,b,addr,_⟩ := (host ..).mp h
    obtain ⟨u,w,auth,op⟩ := (admitted link b).mpr ⟨proto,market,ready,addr,paid⟩
    obtain ⟨post,step,_⟩ := (finished link auth op).2 good
    exact ⟨post,(parsed link post).mpr ⟨u,b,w,auth,op,step⟩⟩

def Receipt (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (e : Env)
    (a c m p y : Raw) (tick cap : UInt64) (shards : UInt16) (step : SvmStep Unit) : Prop :=
  match step with
  | .err _ _ => ¬ Allowed s i xs e a c m p y tick cap shards ∧ OwnerReceipt.visible s step = s
  | .ok _ post => Effects s post i xs e a c m p y tick cap shards

theorem receipt (link : Linked s i xs e a c m p y tick cap shards) :
    Receipt s i xs e a c m p y tick cap shards (Create.entry i s) := by
  cases step : Create.entry i s with
  | ok v post => cases v;exact committed link step
  | err code t =>
    refine ⟨?_,rfl⟩
    intro h
    obtain ⟨post,ok⟩ := (accepted link).mpr h
    rw [step] at ok
    contradiction

end Program.CreateLayoutEntry
