import FlatDefaultToken

namespace Program.FlatDefaultFrame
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
open FlatDefaultSpace (ptr row Space apart)
open FlatDefaultData (Data)
open JournalOpenSpace (Parent)
open FundBuffer (Source)
variable {indices more : List Nat} {data : Bytes} {i : Nat}

def outside (q : Slots) (b : Bundle) (indices : List Nat) (p : Ptr) :=
  ∀ i, i < 19 → i ∈ indices → ¬inSpanNat (dataPtr (ptr q i)) (row b i).raw.data.length p

/-- A step may write its scratch area and only the designated rows.
All other account bytes are framed, including the keys of changed rows. -/
structure Stable (s t : SvmState) (q : Slots) (b : Bundle) (indices : List Nat) : Prop where
  stack : t.stackSp.toNat ≤ s.stackSp.toNat
  keep : ∀ p : Ptr, s.stackSp.toNat ≤ p.toNat → outside q b indices p → t.mem p = s.mem p

theorem Stable.join (h : Stable s t q b indices) (g : Stable t u q b more) :
    Stable s u q b (indices ++ more) := by
  refine ⟨Nat.le_trans g.stack h.stack,?_⟩
  intro p lo out
  exact (g.keep p (Nat.le_trans h.stack lo) (fun i hi mem =>
    out i hi (List.mem_append_right _ mem))).trans (h.keep p lo (fun i hi mem =>
      out i hi (List.mem_append_left _ mem)))

theorem Stable.key (h : Stable s t q b indices) (sp : Space q b) (i : Nat)
    (im : Parent s (ptr q i) (row b i)) (lt : i < 19 := by decide) :
    Address.Stored t (keyPtr (ptr q i)) (row b i).raw.account.key := by
  refine ⟨Nat.le_trans h.stack im.key.above,FundEvent.move im.key.bytes ?_⟩
  intro p lo hi
  refine h.keep p (Nat.le_trans im.key.above lo) ?_
  intro j bound _
  have := sp.keys j i bound lt
  rw [width] at hi
  unfold apart inSpanNat at *
  omega

theorem Stable.shift (h : Stable s t q b indices) (sp : Space q b) (i : Nat)
    (im : BytesAt s (dataPtr (ptr q i)) data) (lo : s.stackSp.toNat ≤ (dataPtr (ptr q i)).toNat)
    (len : data.length = (row b i).raw.data.length) (ne : i ∉ indices := by decide)
    (lt : i < 19 := by decide) : Source t (dataPtr (ptr q i)) data := by
  refine ⟨FundEvent.move im ?_,Nat.le_trans h.stack lo⟩
  intro p low hi
  refine h.keep p (Nat.le_trans lo low) ?_
  intro j bound mem
  have := sp.apart j i bound lt (fun eq => ne (eq ▸ mem))
  unfold apart inSpanNat at *
  omega

theorem Stable.original (h : Stable s t q b indices) (sp : Space q b) (i : Nat)
    (im : Parent s (ptr q i) (row b i)) (ne : i ∉ indices := by decide)
    (lt : i < 19 := by decide) :
    Source t (dataPtr (ptr q i)) (row b i).raw.data :=
  h.shift sp i im.bytes im.above rfl ne lt

theorem stable {n : Nat} (im : FlatDefaultToken.Transfer s t q b n)
    (lo : t.stackSp.toNat ≤ s.stackSp.toNat) : Stable s t q b [11,14] :=
  ⟨lo,fun p l o => im.keep p l (o 11 (by decide) (by decide)) (o 14 (by decide) (by decide))⟩

theorem refundInput (h : Stable s t q b [11,14]) (sp : Space q b) (im : Data s q msg b) :
    FlatDefaultPackets.RefundInput t q b :=
  ⟨h.original sp 0 im.d, h.key sp 18 im.tok, h.key sp 14 im.w,
    h.key sp 9 im.mint, h.key sp 11 im.v, h.key sp 13 im.x, rfl⟩

end Program.FlatDefaultFrame
