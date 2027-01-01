import DefaultRecoveryEligibility
import DefaultRecoveryExtra
import AdlPermitParents

namespace Program.DefaultRecoveryBody
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open DefaultRecoveryRule
open DefaultRecoveryWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open DefaultRecoveryWire (ptrs)
open AdlPermitFields (Data Width)
open CollectSequence (bind)
variable {slot : UInt64} {d : Ptr}
open AdlPermitWitnessed (Ready Exact)
open AdlPermitEligibility (delta start)
open GovernInput (Frame below compose)

structure Service (s : SvmState) (q : Slots) (rt : Runtime) (slot : UInt64)
    (b : Bundle) (rest : List Row) : Prop where
  derives : AdlPermitParents.Responses s (ptrs q) rt (common b)
  clock : ∀ t, DefaultRecoveryWire.accounts q s = .ok () t →
    AdlPermitLive.Clock (start t) rt slot
  page : ∀ t, DefaultRecoveryWire.accounts q s = .ok () t →
    DefaultRecoveryEligibility.Service t q rt b rest

structure Input (s : SvmState) (q : Slots) (rt : Runtime) (slot : UInt64)
    (b : Bundle) (rest : List Row) : Prop where
  service : Service s q rt slot b rest
  im : Data s (ptrs q) (common b)
  width : Width (common b)
  room : 1808 ≤ s.stackSp.toNat
  acc : Ready s q.pid q.first rt rest
  small : rest.length < 2^64
  exactRows : rest.length ≤ 1 → (Exact s q.first rest ↔ ((rows b rest).map (·.raw.account.key)).Nodup)

structure Verified (s t : SvmState) (d : Ptr) (b : Bundle) : Prop where
  frame : ∃ n, Frame s t n
  room : 200 ≤ t.stackSp.toNat
  high : t.stackSp.toNat ≤ d.toNat
  low : d.toNat+32 ≤ s.stackSp.toNat
  debt : BytesAt t d (amount b)

def check (q : Slots) (n : Ptr) : SolanaM Ptr := do
  DefaultRecoveryWire.accounts q
  DefaultRecoveryExtra.parse q n
  let d ← stackAlloc 32
  DefaultRecoveryWire.verify q n d
  return d

theorem parts (q : Slots) (n : Ptr) :
    DefaultRecoveryWire.body q n = (do
      let y ← check q n
      DefaultRecoveryWire.publish q y : SolanaM Unit) := by
  have step (a : Ptr) (f : Ptr → SolanaM Unit) : (pure a >>= f) = f a := rfl
  simp only [DefaultRecoveryWire.body,check,DefaultRecoveryExtra.parse,GovernRole.assoc,step]

theorem grouped (s : SvmState) (q : Slots) (n d : Ptr) :
    check q n s = .ok d t ↔ ∃ u, DefaultRecoveryWire.accounts q s = .ok () u ∧
      DefaultRecoveryExtra.parse q n u = .ok () u ∧ d = delta u ∧
      DefaultRecoveryEligibility.verify q n u = .ok () t := by
  constructor
  · intro op
    obtain ⟨⟨⟩,u,one,tail⟩ := (bind_ok_iff ..).mp op
    obtain ⟨⟨⟩,v,two,next⟩ := (bind_ok_iff ..).mp tail
    have same := DefaultRecoveryExtra.parsed two
    subst v
    rw [bind (show stackAlloc 32 u = .ok (delta u) (start u) by rfl)] at next
    obtain ⟨⟨⟩,w,three,done⟩ := (bind_ok_iff ..).mp next
    obtain ⟨eq,rfl⟩ := (pure_ok_iff ..).mp done
    exact ⟨u,one,two,eq,three⟩
  · rintro ⟨u,one,two,rfl,three⟩
    rw [check,bind one,bind two,bind (show stackAlloc 32 u = .ok (delta u) (start u) by rfl)]
    exact (bind_ok_iff ..).mpr ⟨(),t,three,rfl⟩

theorem checked (h : Input s q rt slot b rest) :
    let step := check q (UInt64.ofNat rest.length) s
    ((∃ y t, step = .ok y t) ↔ approved rt slot b rest) ∧
    (∀ y t, step = .ok y t → Verified s t y b) := by
  have head := AdlPermitParents.checked h.im h.width h.service.derives (by have := h.room;omega)
  have prepared (t : SvmState) (op : DefaultRecoveryWire.accounts q s = .ok () t) :=
    head.frame t op
  have room := h.room
  have audit (t : SvmState) (op : DefaultRecoveryWire.accounts q s = .ok () t) :=
    DefaultRecoveryEligibility.checked (h.service.clock t op)
      (by have := (prepared t op).level;omega) (h.im.later (prepared t op)) h.width
      (AdlPermitWitnessed.later h.acc (prepared t op)) h.small (h.service.page t op)
  have sound (d : Ptr) (t : SvmState) (op : check q (UInt64.ofNat rest.length) s = .ok d t) :
      approved rt slot b rest ∧ Verified s t d b := by
    obtain ⟨u,one,_,rfl,three⟩ := (grouped ..).mp op
    have fr := prepared u one
    have view := audit u one
    obtain ⟨auth,distinct,eligible,preview⟩ := view.1.mp ⟨t,three⟩
    obtain ⟨⟨n,min,cap,f⟩,debt⟩ := view.2 _ three
    have level := fr.level
    have above := f.level
    have pos : (delta u).toNat+32 = u.stackSp.toNat := TickBacking.stack u 32 (by omega)
    have exactRows := h.exactRows (DefaultRecoveryExtra.small eligible.2.2.2.2.1)
    unfold Exact at distinct
    rw [fr.keep _ h.acc.1] at distinct
    exact ⟨⟨head.iff.mp ⟨u,one⟩,auth,exactRows.mp distinct,eligible,preview⟩,
      ⟨⟨_,compose fr f⟩,by omega,by omega,by omega,debt⟩⟩
  refine ⟨⟨fun ⟨y,t,op⟩ => (sound y t op).1,?_⟩,fun y t op => (sound y t op).2⟩
  rintro ⟨parent,auth,unique,eligible,preview⟩
  obtain ⟨u,one⟩ := head.iff.mpr parent
  have fr := prepared u one
  have short := DefaultRecoveryExtra.small eligible.2.2.2.2.1
  have exactRows : Exact u q.first rest := by
    unfold Exact;rw [fr.keep _ h.acc.1];exact (h.exactRows short).mpr unique
  have two := DefaultRecoveryExtra.complete short exactRows
  obtain ⟨t,three⟩ := (audit u one).1.mpr ⟨auth,exactRows,eligible,preview⟩
  exact ⟨delta u,t,(grouped ..).mpr ⟨u,one,two,rfl,three⟩⟩

end Program.DefaultRecoveryBody
