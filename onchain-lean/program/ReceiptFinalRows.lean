import ReceiptFinalFrame
import FlatDefaultChain
import ReceiptFinalReserve

namespace Program.ReceiptFinalRows
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptFinalRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptFinalWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open ReceiptFinalData (Data Width)
open ReceiptFinalSpace (Space ptr row)
open FlatDefaultChain (Chain)
open ReceiptFinalFrame (Stable stable)
open FundBuffer (Source)
open JournalOpenSpace (Parent)
variable {indices : List Nat} {i off : Nat}

/-- Carry full postimages through disjoint stores. The CPI phase writes
only the two token rows and has the only decrements of sp in this phase. -/
structure Rows (s t u : SvmState) (q : Slots) (b : Bundle) (indices : List Nat) : Prop where
  frame : Stable s u q b indices
  trace : traceOf u = traceOf t
  level : u.stackSp = t.stackSp
  bound : ∀ i, i ∈ indices → i < 14
  get : ∀ i, i ∈ indices → BytesAt u (dataPtr (ptr q i)) (row (result b) i).raw.data ∧
    (row (result b) i).raw.data.length = (row b i).raw.data.length

theorem Rows.add (h : Rows s t u q b indices) (sp : Space q b) (i : Nat)
    (out : Chain u v (dataPtr (ptr q i)) (row b i).raw.data (row (result b) i).raw.data off)
    (lt : i < 14 := by decide) (new : i ∉ indices := by decide) : Rows s t v q b (i::indices) := by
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

abbrev changed : List Nat := [13,9,6,10,2,5,8]

theorem Rows.source (h : Rows s t u q b indices) (i : Nat) (im : Parent s (ptr q i) (row b i))
    (mem : i ∈ indices := by decide) :
    Source u (dataPtr (ptr q i)) (row (result b) i).raw.data :=
  ⟨(h.get i mem).1,Nat.le_trans h.frame.stack im.above⟩


open ReceiptFinalHistorical (draw)

theorem paid (x : ReceiptFinalToken.Transfer s t q b (refund b))
    (low : t.stackSp.toNat ≤ s.stackSp.toNat) (w : Width b)
    (a : 0 < draw b.r) (c : 0 < refund b) : Rows s t t q b [5,8] := by
  refine ⟨stable x low,rfl,rfl,?_,?_⟩
  · simp only [List.mem_cons,List.not_mem_nil]
    rintro _ (rfl|rfl|no) <;> first | decide | contradiction
  intro i mem
  simp only [List.mem_cons,List.not_mem_nil] at mem
  rcases mem with rfl | rfl | no
  · change BytesAt t _ (result b).v.raw.data ∧ (result b).v.raw.data.length = b.v.raw.data.length
    simp only [result,staged,a,ite_true,returned,c]
    exact ⟨x.source,(overwrite b.v.raw.data (encode 8 (source b+refund b)) 64
      (by rw [width];have := w.v;omega)).1⟩
  · change BytesAt t _ (result b).w.raw.data ∧ (result b).w.raw.data.length = b.w.raw.data.length
    simp only [result,staged,a,ite_true,returned,c]
    exact ⟨x.custody,(overwrite b.w.raw.data (encode 8 (custody b-refund b)) 64
      (by rw [width];have := w.w;omega)).1⟩
  · contradiction

theorem unchanged (im : Data s q msg b) (c : ¬0 < refund b) : Rows s s s q b [5,8] := by
  refine ⟨⟨Nat.le_refl _,fun _ _ _ => rfl⟩,rfl,rfl,?_,?_⟩
  · simp only [List.mem_cons,List.not_mem_nil]
    rintro _ (rfl|rfl|no) <;> first | decide | contradiction
  intro i mem
  simp only [List.mem_cons,List.not_mem_nil] at mem
  rcases mem with rfl | rfl | no
  · change BytesAt s _ (result b).v.raw.data ∧ (result b).v.raw.data.length = b.v.raw.data.length
    by_cases a : 0 < draw b.r <;> simp only [result,staged,a,ite_true,ite_false,returned,c] <;>
      exact ⟨im.v.bytes,trivial⟩
  · change BytesAt s _ (result b).w.raw.data ∧ (result b).w.raw.data.length = b.w.raw.data.length
    by_cases a : 0 < draw b.r <;> simp only [result,staged,a,ite_true,ite_false,returned,c] <;>
      exact ⟨im.w.bytes,trivial⟩
  · contradiction

end Program.ReceiptFinalRows
