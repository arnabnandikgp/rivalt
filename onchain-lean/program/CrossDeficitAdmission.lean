import CrossDeficitValidate
import CrossDeficitReserve

namespace Program.CrossDeficitAdmission
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}
open BankSlot (Slot)
open CollectSequence (bind)
open AdlPermitHeader (view)
open CrossDeficitWire (Slots)
variable {s t u : SvmState} {p len : Ptr} {q : Slots}
open JournalOpenSpace (Parent)
open GovernInput (Frame)
open CrossDeficitHeader (Images)
open CrossDeficitSeeds CrossDeficitFields
open GovernLookup (domainResult)
open GovernCheck (Spec combine asSpec)
open CrossDeficitWire (slots)
open BankTable (descriptor member)
open StartInput (Input)
open MarketReservesInput (Fresh fresh)
variable {ds : List SerializedAccSpec}
open CrossDeficitInput (headers separate countEq image)
open CrossDeficitParents (Services)
open CrossDeficitRemaining (allowed)
open BankWire (message)
open CrossDeficitValidate (validate suffix)

def audit (q : Slots) (n : Ptr) : SolanaM (Ptr × Ptr) := do
  validate q n
  let ctx ← stackAlloc 256
  let k := (← loadU32 (dataPtr q.margin) 150).toUInt64
  CrossDeficitPortfolio.obligations (dataPtr q.margin) k
  return (ctx,k)

def proceed (q : Slots) (n : Ptr) (y : Ptr × Ptr) : SolanaM Unit := do
  let ctx := y.1
  let ma := dataPtr q.margin
  let clock ← stackAlloc 40
  Owner.check ((← getClock clock) == 0)
  PlacementMarkets.setup ctx q.domain q.pid q.first n clock
  let cash ← loadU64 ma 83
  CancelKeeperTotals.start (ctx+160) cash
  CrossDeficitPortfolio.group ctx ma y.2 0
  CrossDeficitPortfolio.group ctx ma y.2 4
  CrossDeficitPortfolio.group ctx ma y.2 8
  CrossDeficitPortfolio.group ctx ma y.2 12
  SolanaM.require (cash <= 1000000000000000 && (← loadU64 ma 91) <= cash &&
    (← loadU64 ctx 16) == 0) 6027
  CrossDeficit.record ctx ma q.session y.2

theorem parts (q : Slots) (n : Ptr) :
    CrossDeficitWire.route q n = (audit q n >>= proceed q n) := by
  simp only [CrossDeficitWire.route,CrossDeficitPortfolio.read,audit,validate,GovernRole.assoc]
  rfl

abbrev ctx (s : SvmState) := s.stackSp-256
abbrev alloc (s : SvmState) := {s with stackSp := ctx s}
abbrev size (s : SvmState) (q : Slots) := (s.readU32 (dataPtr q.margin+150)).toUInt64

theorem grouped {n : Ptr} {y : Ptr × Ptr} :
    audit q n s = .ok y u ↔ ∃ t, validate q n s = .ok () t ∧
      CrossDeficitPortfolio.obligations (dataPtr q.margin) (size t q) (alloc t) = .ok () u ∧
      y = (ctx t,size t q) := by
  constructor
  · intro op
    obtain ⟨⟨⟩,t,one,tail⟩ := (bind_ok_iff ..).mp op
    rw [bind (show stackAlloc 256 t = .ok (ctx t) (alloc t) by rfl),
      bind (RouteRule.intLoad ..)] at tail
    obtain ⟨⟨⟩,v,two,done⟩ := (bind_ok_iff ..).mp tail
    obtain ⟨eq,rfl⟩ := (pure_ok_iff ..).mp done
    exact ⟨t,one,two,eq⟩
  · rintro ⟨t,one,two,rfl⟩
    rw [audit,bind one,bind (show stackAlloc 256 t = .ok (ctx t) (alloc t) by rfl),
      bind (RouteRule.intLoad ..)]
    exact (bind_ok_iff ..).mpr ⟨(),u,two,rfl⟩

abbrev verified (rt : Runtime) (b : Bundle) (ds : List SerializedAccSpec) (rest : List Row)
    (ix : Bytes) :=
  CrossDeficitValidate.check rt b ds rest ix ∧ count b ≤ 16 ∧ reserved b = (word b.ma.raw 91).toNat

theorem allocated (room : 256 ≤ t.stackSp.toNat) : Frame t (alloc t) 256 := by
  refine ⟨?_,fun _ _ => rfl,rfl⟩
  change (t.stackSp-256).toNat + 256 = t.stackSp.toNat
  rw [u64_sub_toNat_noWrap (by exact room),show (256:Ptr).toNat = 256 by rfl]
  omega

theorem effect (im : Data s q b) (w : Width b) (fr : Frame s t 304)
    (room : 560 ≤ s.stackSp.toNat) (u : SvmState) :
    (size t q).toNat = count b ∧
    (CrossDeficitPortfolio.obligations (dataPtr q.margin) (size t q) (alloc t) = .ok () u ↔
      count b ≤ 16 ∧ reserved b = (word b.ma.raw 91).toNat ∧ u = alloc t) := by
  have n : (size t q).toNat = count b := by
    rw [size,UInt32.toNat_toUInt64]
    exact read32 (im.later fr).ma.bytes 150 (by have := w.ma;omega)
  have start := allocated (t:=t) (by have := fr.level;omega)
  exact ⟨n,CrossDeficitReserve.checked ((im.later fr).later start).ma.bytes w.tail n⟩

theorem checked (h : Input s p len ds rt (rows b rest))
    (address : separate b ∧ header rt b → Services s (slots p ds len) rt b)
    (wide : 24 ≤ len.toNat) (room : 560 ≤ s.stackSp.toNat) :
    let step := audit (slots p ds len) (suffix ds) s
    ((∃ y t, step = .ok y t) ↔ verified rt b ds rest (message s p ds len)) ∧
    (∀ y t, step = .ok y t →
      Frame s t 560 ∧ y.1 = t.stackSp ∧ y.2.toNat = count b) := by
  have spec := CrossDeficitValidate.accepted h address wide (by omega)
  have result (t : SvmState)
      (op : validate (slots p ds len) (suffix ds) s = .ok () t) (u : SvmState) :=
    effect (image h (spec.iff.mp ⟨t,op⟩).1.1).2.1 (width (spec.iff.mp ⟨t,op⟩).1.2)
      (spec.frame t op) room u
  refine ⟨⟨?_,?_⟩,?_⟩
  · rintro ⟨y,u,op⟩
    obtain ⟨t,start,tail,_⟩ := grouped.mp op
    obtain ⟨lim,valid,_⟩ := (result t start u).2.mp tail
    exact ⟨spec.iff.mp ⟨_,start⟩,lim,valid⟩
  · rintro ⟨yes,lim,valid⟩
    obtain ⟨t,start⟩ := spec.iff.mpr yes
    exact ⟨_,_,grouped.mpr ⟨t,start,(result t start (alloc t)).2.mpr ⟨lim,valid,rfl⟩,rfl⟩⟩
  · intro y u op
    obtain ⟨t,start,tail,rfl⟩ := grouped.mp op
    obtain ⟨n,more⟩ := result t start u
    obtain ⟨_,_,eq⟩ := more.mp tail
    subst u
    have fr := spec.frame t start
    exact ⟨GovernInput.compose fr (allocated (by have := fr.level;omega)),rfl,n⟩

end Program.CrossDeficitAdmission
