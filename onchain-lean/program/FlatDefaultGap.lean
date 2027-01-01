import FlatDefaultData
import SweepFeesBuffer

namespace Program.FlatDefaultGap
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
open FundBuffer (Prefix Source headerBytes)
open EventBuffer (descriptor)
open Governance (field asBytes)
open AdlPermitRule (address)
open CollectSequence (bind)
open SweepFeesBuffer (constant octet)

variable {front gap tail : Bytes} {r : Ptr} {risk : Raw}

/-- The handler emits the first two groups of fields before filling
the eight-byte epoch hole. The old scratch contents are irrelevant. -/
theorem skip (h : Prefix 296 s t p front 45) :
    ∃ xs : Bytes, xs.length = 8 ∧ Prefix 296 s t p (front ++ xs) 53 := by
  let dst := p+16+UInt64.ofNat 45
  let hole := encode 8 (t.readU64 dst).toNat
  have len : hole.length = 8 := width ..
  have data : Output.Span t dst hole := Output.word64 rfl
  refine ⟨hole,len,?_,by rw [List.length_append,h.length,len]⟩
  exact EventBuffer.extend h.frame h.atEnd (by rw [h.length,len];decide)
    (by rw [len];decide) data (fun _ _ => rfl) rfl

theorem replace {epoch : Bytes} (a : front.length = 61) (c : gap.length = 8)
    (d : epoch.length = 8) :
    put ((front ++ gap) ++ tail) 61 epoch = (front ++ epoch) ++ tail := by
  rw [put,← a,d,← c,←List.length_append,List.drop_left]
  simp only [List.append_assoc,List.take_left]

theorem fill (h : Prefix 296 s t p ((front ++ gap) ++ tail) 109) (f : front.length = 61)
    (g : gap.length = 8) (src : Source s r risk.data) (w : 243 ≤ risk.data.length) :
    ∃ u, memcpy (p+16+45) (r+222) 8 t = .ok () u ∧
      Prefix 296 s u p ((front ++ field risk 222 8) ++ tail) 109 := by
  have piece : Source s (r+222) (field risk 222 8) := src.part 222 8 (by omega)
  have len : (field risk 222 8).length = 8 := by simp [field];omega
  have room := h.frame.room
  have low := piece.above
  have original := FundEvent.move (t:=t) piece.image (fun i l _ => h.frame.keeps i (Nat.le_trans low l))
  have span : BytesAt t p ((front ++ gap) ++ tail) :=
    ⟨by rw [h.length];have := s.stackSp.toNat_lt;omega,h.frame.bytes⟩
  obtain ⟨op,data⟩ := CreateStore.copy span original 61 8 len (by decide) (by rw [h.length];decide)
    (.inl (by rw [h.length];omega))
  have eq := replace (tail:=tail) f g len
  rw [eq] at data
  have size := h.length
  simp only [List.length_append,f,g] at size
  have final : ((front ++ field risk 222 8) ++ tail).length = 16+109 := by
    rw [List.length_append,List.length_append,f,len];exact size
  refine ⟨_,by rw [UInt64.add_assoc];exact op,⟨room,data.data.data,?_,data.quiet.trans h.frame.trace⟩,final⟩
  intro x hi
  exact (data.frame x (by rw [final];unfold inSpanNat;omega)).trans (h.frame.keeps _ hi)

end Program.FlatDefaultGap
