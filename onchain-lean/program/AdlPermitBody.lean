import AdlPermitExtra

namespace Program.AdlPermitBody
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open AdlPermitRule
open AdlPermitWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open AdlPermitFields (Data Width)
open AdlPermitPlan (admitCase)
open FundChunk (Chunk)
open CollectSequence (bind)
variable {slot : UInt64} {k : UInt8} {d : Ptr}
open AdlPermitWitnessed (Ready Exact)
open AdlPermitEligibility (delta start value)
open GovernInput (Frame below compose)

structure Service (s : SvmState) (q : Slots) (rt : Runtime) (slot : UInt64)
    (b : Bundle) (rest : List Row) : Prop where
  room : 1896 ≤ s.stackSp.toNat
  derives : AdlPermitParents.Responses s q rt b
  clock : ∀ t, AdlPermitWire.accounts q s = .ok () t →
    AdlPermitLive.Clock (start t) rt slot
  page : ∀ t, AdlPermitWire.accounts q s = .ok () t →
    AdlPermitAudit.Service (start t) q rt b rest

structure Input (s : SvmState) (q : Slots) (rt : Runtime) (slot : UInt64)
    (msg : Bytes) (b : Bundle) (rest : List Row) : Prop where
  service : Service s q rt slot b rest
  im : Data s q b
  width : Width b
  ix : BytesAt s q.ix msg
  len : msg.length = q.len.toNat
  high : s.stackSp.toNat ≤ q.ix.toNat
  acc : Ready s q.pid q.first rt rest
  small : rest.length < 2^64
  exactRows : rest.length ≤ 1 → (Exact s q.first rest ↔ ((rows b rest).map (·.raw.account.key)).Nodup)

structure Verified (s t : SvmState) (d : Ptr) (b : Bundle) : Prop where
  frame : ∃ n, Frame s t n
  room : 288 ≤ t.stackSp.toNat
  high : t.stackSp.toNat ≤ d.toNat
  low : d.toNat + 32 ≤ s.stackSp.toNat
  amount : BytesAt t d (value b)

def check (q : Slots) (n : Ptr) : SolanaM (Bool × Ptr) := do
  AdlPermitWire.accounts q
  let flag ← AdlPermitExtra.parse q n
  let d ← stackAlloc 32
  AdlPermitWire.verify q n d
  return (flag,d)

theorem parts (q : Slots) (n : Ptr) (k : UInt8) :
    AdlPermitWire.body q n k = (do
      let y ← check q n
      AdlPermitWire.publish q y.2 k y.1 : SolanaM Unit) := by
  simp only [AdlPermitWire.body,check,AdlPermitExtra.parse,GovernRole.assoc]
  rfl

theorem grouped (s : SvmState) (q : Slots) (n : Ptr) (flag : Bool) (d : Ptr) :
    check q n s = .ok (flag,d) t ↔ ∃ u v, AdlPermitWire.accounts q s = .ok () u ∧
      AdlPermitExtra.parse q n u = .ok flag v ∧ d = delta v ∧
      AdlPermitEligibility.verify q n v = .ok () t := by
  constructor
  · intro op
    obtain ⟨⟨⟩,u,one,tail⟩ := (bind_ok_iff ..).mp op
    obtain ⟨x,v,two,next⟩ := (bind_ok_iff ..).mp tail
    rw [bind (show stackAlloc 32 v = .ok (delta v) (start v) by rfl)] at next
    obtain ⟨⟨⟩,w,three,done⟩ := (bind_ok_iff ..).mp next
    obtain ⟨eq,rfl⟩ := (pure_ok_iff ..).mp done
    cases eq
    exact ⟨u,v,one,two,rfl,three⟩
  · rintro ⟨u,v,one,two,rfl,three⟩
    rw [check,bind one,bind two,bind (show stackAlloc 32 v = .ok (delta v) (start v) by rfl)]
    exact (bind_ok_iff ..).mpr ⟨(),t,three,rfl⟩

theorem checked (h : Input s q rt slot msg b rest) :
    let step := check q (UInt64.ofNat rest.length) s
    ((∃ y t, step = .ok y t) ↔ approved rt slot msg b rest) ∧
    (∀ y t, step = .ok y t → y.1 = named msg ∧ Verified s t y.2 b) := by
  have head := AdlPermitParents.checked h.im h.width h.service.derives
    (by have := h.service.room;omega)
  have prepared (t : SvmState) (op : AdlPermitWire.accounts q s = .ok () t) :=
    head.frame t op
  have room := h.service.room
  have audit (t : SvmState) (op : AdlPermitWire.accounts q s = .ok () t) (good : form msg) :=
    AdlPermitEligibility.checked (h.service.clock t op)
      (by have := (prepared t op).level;omega) (h.im.later (prepared t op)) h.width
      (OwnerScratch.keepInput h.ix h.high (below (prepared t op)))
      (by have := (prepared t op).level;have := h.high;omega)
      good (AdlPermitWitnessed.later h.acc (prepared t op)) h.small (h.service.page t op)
  have sound (y : Bool × Ptr) (t : SvmState) (op : check q (UInt64.ofNat rest.length) s = .ok y t) :
      approved rt slot msg b rest ∧ y.1 = named msg ∧ Verified s t y.2 b := by
    obtain ⟨flag,d⟩ := y
    obtain ⟨u,v,one,two,rfl,three⟩ := (grouped ..).mp op
    have fr := prepared u one
    obtain ⟨good,rfl,same⟩ := AdlPermitExtra.parsed (OwnerScratch.keepInput h.ix h.high (below fr)) h.len two
    subst v
    have view := audit u one good
    obtain ⟨terms,distinct,eligible⟩ := view.1.mp ⟨t,three⟩
    obtain ⟨n,min,cap,f,amount⟩ := view.2 _ three
    have level := fr.level
    have above := f.level
    have pos : (delta u).toNat+32 = u.stackSp.toNat := TickBacking.stack u 32 (by omega)
    have exactRows := h.exactRows (AdlPermitExtra.small eligible.2.2.2.2.1)
    unfold Exact at distinct
    rw [fr.keep _ h.acc.1] at distinct
    exact ⟨⟨head.iff.mp ⟨u,one⟩,good,terms,exactRows.mp distinct,eligible⟩,rfl,
      ⟨⟨_,compose fr f⟩,by omega,by change _ ≤ (delta u).toNat;omega,
        by change (delta u).toNat+32 ≤ _;omega,amount⟩⟩
  refine ⟨⟨fun ⟨y,t,op⟩ => (sound y t op).1,?_⟩,fun y t op => (sound y t op).2⟩
  rintro ⟨parent,good,terms,unique,eligible⟩
  obtain ⟨u,one⟩ := head.iff.mpr parent
  have fr := prepared u one
  have short := AdlPermitExtra.small eligible.2.2.2.2.1
  have exactRows : Exact u q.first rest := by
    unfold Exact;rw [fr.keep _ h.acc.1];exact (h.exactRows short).mpr unique
  have two := AdlPermitExtra.complete (OwnerScratch.keepInput h.ix h.high (below fr)) h.len good short exactRows
  obtain ⟨t,three⟩ := (audit u one good).1.mpr ⟨terms,exactRows,eligible⟩
  exact ⟨(_,delta u),t,(grouped ..).mpr ⟨u,u,one,two,rfl,three⟩⟩

end Program.AdlPermitBody
