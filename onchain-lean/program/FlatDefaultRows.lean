import FlatDefaultChain
import FlatDefaultMove

namespace Program.FlatDefaultRows
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open FlatDefaultRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open FlatDefaultWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open FlatDefaultSpace (Space)
open FlatDefaultData (Data Width)
open FlatDefaultBudget (charges residues nfit rfit)
open FlatDefaultReserve (atom returned)
open FlatDefaultToken (Transfer Called Drawn Returned Service)
open FlatDefaultFrame (Stable stable refundInput)
open FlatDefaultPackets (returnPayment)
open FlatDefaultSeedsTable (payout)
open SweepFeesMath (plus minus)
open LaneEndSigns (wordNat)
open SweepFeesEligible (load)
open FundSpec (Spec)

open FlatDefaultChain (Chain)
open FlatDefaultSpace (ptr row)
open FlatDefaultMove (Paid)
open FundBuffer (Source)
open JournalOpenSpace (Parent)
variable {indices : List Nat} {i off : Nat}

/-- Carry full postimages through disjoint stores. The CPI phase writes
only the two token rows and has the only decrements of sp in this phase. -/
structure Rows (s t u : SvmState) (q : Slots) (b : Bundle) (indices : List Nat) : Prop where
  frame : Stable s u q b indices
  trace : traceOf u = traceOf t
  level : u.stackSp = t.stackSp
  bound : ∀ i, i ∈ indices → i < 19
  get : ∀ i, i ∈ indices → BytesAt u (dataPtr (ptr q i)) (row (result b) i).raw.data ∧
    (row (result b) i).raw.data.length = (row b i).raw.data.length

theorem init (h : Paid s t q b) (w : Width b) : Rows s t t q b [11,14] := by
  refine ⟨h.frame,rfl,rfl,?_,?_⟩
  · simp only [List.mem_cons,List.not_mem_nil]
    rintro _ (rfl|rfl|no) <;> first | decide | contradiction
  intro i mem
  simp only [List.mem_cons,List.not_mem_nil] at mem
  rcases mem with rfl | rfl | no
  · exact ⟨h.vault,(overwrite b.v.raw.data (encode 8 (source b-net b)) 64
      (by rw [width];have := w.v;omega)).1⟩
  · exact ⟨h.custody,(overwrite b.w.raw.data (encode 8 (custody b+net b)) 64
      (by rw [width];have := w.w;omega)).1⟩
  · contradiction

theorem Rows.add (h : Rows s t u q b indices) (sp : Space q b) (i : Nat)
    (out : Chain u v (dataPtr (ptr q i)) (row b i).raw.data (row (result b) i).raw.data off)
    (lt : i < 19 := by decide) (new : i ∉ indices := by decide) : Rows s t v q b (i::indices) := by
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

abbrev changed : List Nat := [15,4,7,5,12,8,16,11,14]

theorem Rows.source (h : Rows s t u q b indices) (i : Nat) (im : Parent s (ptr q i) (row b i))
    (mem : i ∈ indices := by decide) :
    Source u (dataPtr (ptr q i)) (row (result b) i).raw.data :=
  ⟨(h.get i mem).1,Nat.le_trans h.frame.stack im.above⟩

end Program.FlatDefaultRows
