import ReceiptMaterialFrame
import FlatDefaultChain


namespace Program.ReceiptMaterialRows
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptMaterialRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptMaterialWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open ReceiptMaterialData (Data Width)
open ReceiptMaterialSpace (Space ptr row)
open FlatDefaultChain (Chain)
open ReceiptMaterialFrame (Stable)
open FundBuffer (Source)
open JournalOpenSpace (Parent)
variable {indices : List Nat} {i off : Nat}

/-- Disjoint stores retain every previously established postimage. -/
structure Rows (s u : SvmState) (q : Slots) (b : Bundle) (indices : List Nat) : Prop where
  frame : Stable s u q b indices
  trace : traceOf u = traceOf s
  level : u.stackSp = s.stackSp
  bound : ∀ i, i ∈ indices → i < b.size
  get : ∀ i, i ∈ indices → BytesAt u (dataPtr (ptr q i)) (row (result b) i).raw.data ∧
    (row (result b) i).raw.data.length = (row b i).raw.data.length

theorem Rows.add (h : Rows s u q b indices) (sp : Space q b) (i : Nat)
    (out : Chain u v (dataPtr (ptr q i)) (row b i).raw.data (row (result b) i).raw.data off)
    (lt : i < b.size) (new : i ∉ indices := by decide) : Rows s v q b (i::indices) := by
  refine ⟨⟨by rw [out.level];exact h.frame.stack,?_⟩,out.out.quiet.trans h.trace,
    out.level.trans h.level,?_,?_⟩
  · intro p lo outp
    exact (out.out.frame p (by rw [out.len];exact outp i lt (List.mem_cons_self ..))).trans
      (h.frame.keep p lo fun j bound mem => outp j bound (List.mem_cons_of_mem i mem))
  · intro j mem
    rcases List.mem_cons.mp mem with rfl|m
    · exact lt
    · exact h.bound j m
  · intro j mem
    rcases List.mem_cons.mp mem with rfl|m
    · exact ⟨out.out.data,out.len⟩
    obtain ⟨im,len⟩ := h.get j m
    exact ⟨CreateStore.preserved out.out im (by
      rw [out.len,len]
      exact sp.apart i j lt (h.bound j m) (fun eq => new (eq.symm ▸ m))),len⟩

def changed (b : Bundle) : List Nat :=
  if b.extra then [8,7,5,4,3,2] else [7,5,4,3,2]

theorem Rows.source (h : Rows s u q b indices) (i : Nat) (im : Parent s (ptr q i) (row b i))
    (mem : i ∈ indices := by decide) :
    Source u (dataPtr (ptr q i)) (row (result b) i).raw.data :=
  ⟨(h.get i mem).1,Nat.le_trans h.frame.stack im.above⟩


theorem initial (s : SvmState) (q : Slots) (b : Bundle) : Rows s s q b [] :=
  ⟨⟨Nat.le_refl _,fun _ _ _ => rfl⟩,rfl,rfl,by simp,by simp⟩

end Program.ReceiptMaterialRows
