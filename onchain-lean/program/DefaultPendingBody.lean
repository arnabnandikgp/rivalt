import DefaultPendingExtra
import DefaultPendingEligibility
import DefaultPendingPlan

namespace Program.DefaultPendingBody
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open DefaultPendingRule
open DefaultPendingWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open DefaultPendingFields (Data Width)
open DefaultPendingPlan (admitCase)
open FundChunk (Chunk)
open CollectSequence (bind)
variable {slot : UInt64} {k : UInt8} {d : Ptr}
open AdlPermitWitnessed (Ready Exact)
open AdlPermitEligibility (delta start)
open GovernInput (Frame below compose)

structure Service (s : SvmState) (q : Slots) (rt : Runtime) (slot : UInt64)
    (b : Bundle) (rest : List Row) : Prop where
  room : 1512 ≤ s.stackSp.toNat
  derives : DefaultPendingParents.Responses s q rt b
  clock : ∀ t, DefaultPendingWire.accounts q s = .ok () t →
    AdlPermitLive.Clock (start t) rt slot
  page : ∀ t, DefaultPendingWire.accounts q s = .ok () t →
    DefaultPendingEligibility.Service t q rt b rest

structure Input (s : SvmState) (q : Slots) (rt : Runtime) (slot : UInt64)
    (msg : Bytes) (b : Bundle) (rest : List Row) : Prop where
  service : Service s q rt slot b rest
  im : Data s q b
  width : Width b
  ix : BytesAt s q.ix msg
  len : 16 ≤ msg.length
  high : s.stackSp.toNat ≤ q.ix.toNat
  acc : Ready s q.pid q.first rt rest
  small : rest.length < 2^64
  exactRows : rest.length ≤ 1 → (Exact s q.first rest ↔ ((rows b rest).map (·.raw.account.key)).Nodup)

structure Verified (s t : SvmState) (d : Ptr) (slot : UInt64) (b : Bundle) : Prop where
  frame : ∃ n, Frame s t n
  room : 168 ≤ t.stackSp.toNat
  high : t.stackSp.toNat+40 ≤ d.toNat
  low : d.toNat + 32 ≤ s.stackSp.toNat
  debt : BytesAt t d (amount b)
  observed : BytesAt t (d-40) (encode 8 slot.toNat)
  bounds : ActivateBounds.Valid b.risk.raw

def check (q : Slots) (n : Ptr) : SolanaM (Ptr × Ptr) := do
  DefaultPendingWire.accounts q
  DefaultPendingExtra.parse q n
  let d ← stackAlloc 32
  let clk ← stackAlloc 40
  DefaultPendingWire.verify q n d clk
  DefaultPending.policy (dataPtr q.risk) q.ix
  return (d,clk)

theorem parts (q : Slots) (n : Ptr) (k : UInt8) :
    DefaultPendingWire.body q n k = (do
      let y ← check q n
      DefaultPendingWire.publish q y.1 y.2 k : SolanaM Unit) := by
  simp only [DefaultPendingWire.body,check,DefaultPendingExtra.parse,GovernRole.assoc]
  rfl

theorem grouped (s : SvmState) (q : Slots) (n d c : Ptr) :
    check q n s = .ok (d,c) t ↔ ∃ u, DefaultPendingWire.accounts q s = .ok () u ∧
      DefaultPendingExtra.parse q n u = .ok () u ∧ d = delta u ∧ c = d-40 ∧
      DefaultPendingEligibility.verify q n u = .ok () t := by
  constructor
  · intro op
    obtain ⟨⟨⟩,u,one,tail⟩ := (bind_ok_iff ..).mp op
    obtain ⟨⟨⟩,v,two,next⟩ := (bind_ok_iff ..).mp tail
    have same := DefaultPendingExtra.parsed two
    subst v
    rw [bind (show stackAlloc 32 u = .ok (delta u) (start u) by rfl),
      bind (show stackAlloc 40 (start u) = .ok (delta u-40) (AdlPermitLive.start (start u)) by rfl)] at next
    obtain ⟨⟨⟩,w,three,last⟩ := (bind_ok_iff ..).mp next
    obtain ⟨⟨⟩,z,four,done⟩ := (bind_ok_iff ..).mp last
    obtain ⟨eq,rfl⟩ := (pure_ok_iff ..).mp done
    cases eq
    refine ⟨u,one,two,rfl,rfl,?_⟩
    rw [DefaultPendingEligibility.verify,bind (show stackAlloc 32 u = .ok (delta u) (start u) by rfl),
      bind (show stackAlloc 40 (start u) = .ok (delta u-40) (AdlPermitLive.start (start u)) by rfl),
      bind three]
    exact four
  · rintro ⟨u,one,two,rfl,rfl,three⟩
    rw [DefaultPendingEligibility.verify,bind (show stackAlloc 32 u = .ok (delta u) (start u) by rfl),
      bind (show stackAlloc 40 (start u) = .ok (delta u-40) (AdlPermitLive.start (start u)) by rfl)] at three
    obtain ⟨⟨⟩,w,op,done⟩ := (bind_ok_iff ..).mp three
    rw [check,bind one,bind two,bind (show stackAlloc 32 u = .ok (delta u) (start u) by rfl),
      bind (show stackAlloc 40 (start u) = .ok (delta u-40) (AdlPermitLive.start (start u)) by rfl),
      bind op,bind done]
    rfl

theorem checked (h : Input s q rt slot msg b rest) :
    let step := check q (UInt64.ofNat rest.length) s
    ((∃ y t, step = .ok y t) ↔ approved rt slot msg b rest) ∧
    (∀ y t, step = .ok y t → y.2 = y.1-40 ∧ Verified s t y.1 slot b) := by
  have head := DefaultPendingParents.checked h.im h.width h.service.derives
    (by have := h.service.room;omega)
  have prepared (t : SvmState) (op : DefaultPendingWire.accounts q s = .ok () t) :=
    head.frame t op
  have room := h.service.room
  have audit (t : SvmState) (op : DefaultPendingWire.accounts q s = .ok () t) :=
    DefaultPendingEligibility.checked (h.service.clock t op)
      (by have := (prepared t op).level;omega) (h.im.later (prepared t op)) h.width
      (OwnerScratch.keepInput h.ix h.high (below (prepared t op))) h.len
      (by have := (prepared t op).level;have := h.high;omega)
      (AdlPermitWitnessed.later h.acc (prepared t op)) h.small (h.service.page t op)
  have sound (y : Ptr × Ptr) (t : SvmState) (op : check q (UInt64.ofNat rest.length) s = .ok y t) :
      approved rt slot msg b rest ∧ y.2 = y.1-40 ∧ Verified s t y.1 slot b := by
    obtain ⟨d,c⟩ := y
    obtain ⟨u,one,_,rfl,rfl,three⟩ := (grouped ..).mp op
    have fr := prepared u one
    have view := audit u one
    obtain ⟨clear,distinct,eligible,preview⟩ := view.1.mp ⟨t,three⟩
    obtain ⟨⟨n,min,cap,f⟩,debt,observed⟩ := view.2 _ three
    have level := fr.level
    have above := f.level
    have pos : (delta u).toNat+32 = u.stackSp.toNat := TickBacking.stack u 32 (by omega)
    have exactRows := h.exactRows (DefaultPendingExtra.small eligible.2.2.2.2.1)
    unfold Exact at distinct
    rw [fr.keep _ h.acc.1] at distinct
    exact ⟨⟨head.iff.mp ⟨u,one⟩,clear,exactRows.mp distinct,eligible,preview⟩,rfl,
      ⟨⟨_,compose fr f⟩,by omega,by change _ ≤ (delta u).toNat;omega,
        by change (delta u).toNat+32 ≤ _;omega,debt,observed,DefaultPendingLive.bounds eligible.1 (h.service.clock u one)⟩⟩
  refine ⟨⟨fun ⟨y,t,op⟩ => (sound y t op).1,?_⟩,fun y t op => (sound y t op).2⟩
  rintro ⟨parent,clear,unique,eligible,preview⟩
  obtain ⟨u,one⟩ := head.iff.mpr parent
  have fr := prepared u one
  have short := DefaultPendingExtra.small eligible.2.2.2.2.1
  have exactRows : Exact u q.first rest := by
    unfold Exact;rw [fr.keep _ h.acc.1];exact (h.exactRows short).mpr unique
  have two := DefaultPendingExtra.complete short exactRows
  obtain ⟨t,three⟩ := (audit u one).1.mpr ⟨clear,exactRows,eligible,preview⟩
  exact ⟨(delta u,delta u-40),t,(grouped ..).mpr ⟨u,one,two,rfl,rfl,three⟩⟩

end Program.DefaultPendingBody
