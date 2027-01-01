import CohortCloseEventHistory
import CohortCloseEventArrival

namespace Program.CohortCloseEventMovementStart
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open OrderRule (Row)
open FundBuffer (Prefix headerBytes)
open EventBuffer (descriptor)
open Governance (field)
open CollectSequence (bind)
variable {s t u v : SvmState} {ctx ex p : Ptr} {e : OrderRule.Row} {old dest : Bytes}
open CohortCloseEventInput

open CohortCloseEventHistory (bump)
open CohortCloseEventDetail (flag lengths prior)
open CohortCloseEventArrival (current)
open CollectLogLevel (Stable)

def total (old dest : Bytes) := UInt64.ofNat (87+size old+size dest)
def initial (p : Ptr) (e : Row) (old dest : Bytes) :=
  headerBytes p (total old dest) 0x69ba7d4503072022 ++ field e.raw 42 32 ++ field e.raw 75 6 ++
  field e.raw 10 32 ++ next e 108

def copy (ex p : Ptr) : SolanaM Unit := do
  let e := p+16
  memcpy (e+9) (ex+42) 32
  memcpy (e+41) (ex+75) 6
  memcpy (e+47) (ex+10) 32
  bump p 79 ex 108

theorem stable (ex p : Ptr) : Stable (copy ex p) := by
  simp only [copy,bump]
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
  intro _
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) ?_
  intro _
  exact (by intro s x t h;cases h;rfl)

theorem start (src : Movement s ctx ex e old dest)
    (h : Prefix 256 s t p (headerBytes p (total old dest) 0x69ba7d4503072022) 9) :
    ∃ u, copy ex p t = .ok () u ∧ Prefix 256 s u p (initial p e old dest) 87 := by
  have sz := src.width
  obtain ⟨_,o1,c⟩ := h.field src.record 42 32 (by omega)
  obtain ⟨_,o2,d⟩ := c.field src.record 75 6 (by omega)
  obtain ⟨_,o3,f⟩ := d.field src.record 10 32 (by omega)
  obtain ⟨u,o4,g⟩ := incr f src.record 108 sz
  refine ⟨u,?_,g⟩
  rw [copy]
  refine (bind_ok_iff ..).mpr ⟨(),_,o1,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o2,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,o3,?_⟩
  exact o4

theorem records (src : Movement s ctx ex e old dest) (h : Prefix 256 s t p (initial p e old dest) 87) :
    ∃ v u, CohortCloseEmit.detail (p+16+87) (ctx+240) t = .ok () v ∧
      CohortCloseEmit.arrival (p+16+87+UInt64.ofNat (size old)) (ctx+328) ex v = .ok () u ∧
      Prefix 256 s u p (descriptor p (total old dest) ++ movement e old dest)
        (87+size old+size dest) := by
  obtain ⟨v,first,h1⟩ := prior src.prior h
  obtain ⟨u,last,z⟩ := current src.current src.record src.width
    (by have := lengths old;omega) h1
  rw [UInt64.ofNat_add,←UInt64.add_assoc] at last
  refine ⟨v,u,first,last,?_⟩
  simp only [initial,headerBytes,CohortCloseEventInput.movement,List.append_assoc] at z ⊢
  exact z

end Program.CohortCloseEventMovementStart
