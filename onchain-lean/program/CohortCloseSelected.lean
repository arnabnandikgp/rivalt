import CohortCloseView
import SweepFeesEligible

namespace Program.CohortCloseSelected
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open CohortCloseRule
open CohortCloseWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows tail post out : List Row} {b : Bundle} {q : Slots}

open CohortCloseView (View)
open ReceiptFinalHistorical (atoms)
open CollectSequence (bind)
open RouteRule (byteLoad wordLoad halfLoad)
open SweepFeesEligible (requireStep)

theorem readByte (im : BytesAt s p msg) (i : Nat) (hi : i < msg.length) :
    (s.readU8 (p+UInt64.ofNat i)).toNat = Wire.read msg i 1 := by
  symm
  apply equalBytes im _ _ _ hi (UInt8.toNat_lt _)
  intro j small
  obtain rfl := show j = 0 by omega
  simp [SvmState.readU8]

abbrev operation (q : Slots) : SolanaM Unit :=
  CohortCloseSource.selected (dataPtr q.risk) (dataPtr q.ly) (dataPtr q.ex) q.ix

theorem checked (im : View s q msg b) (hd : header rt b) (n : 84 ≤ msg.length) :
    operation q s = .ok () t ↔ layout msg b ∧ t = s := by
  have w := CohortCloseView.width hd
  have r : BytesAt s (dataPtr q.risk) b.risk.raw.data := im.data.risk.bytes
  have e : BytesAt s (dataPtr q.ex) b.ex.raw.data := im.data.r.bytes
  have l : BytesAt s (dataPtr q.ly) b.ly.raw.data := im.data.layout.bytes
  have i : BytesAt s q.ix msg := im.data.ix
  have sw : 243 ≤ b.risk.raw.data.length := w.risk
  have ew : 124 ≤ b.ex.raw.data.length := w.r
  have lw : 64 ≤ b.ly.raw.data.length := w.layout
  have status : s.readU8 (dataPtr q.risk+213) = byte b.risk.raw 213 :=
    AccountImage.asByte r 213 (by omega)
  have rev : s.readU64 (dataPtr q.risk+214) = s.readU64 (q.ix+68) ↔
      atoms b.risk 214 = Wire.read msg 68 8 := by
    rw [← UInt64.toNat_inj];exact iff_of_eq (congr (congrArg Eq (read64 r 214 (by omega))) (read64 i 68 (by omega)))
  have nonce : s.readU64 (dataPtr q.ex+108) = s.readU64 (q.ix+76) ↔
      atoms b.ex 108 = Wire.read msg 76 8 := by
    rw [← UInt64.toNat_inj];exact iff_of_eq (congr (congrArg Eq (read64 e 108 (by omega))) (read64 i 76 (by omega)))
  have gen : s.readU64 (q.ix+52) = 1 ↔ Wire.read msg 52 8 = 1 := by
    rw [← UInt64.toNat_inj]
    exact iff_of_eq (congrArg (· = 1) (read64 i 52 (by omega)))
  have off : s.readU8 (q.ix+51) < 64 ↔ (origin msg).offset < 64 := by
    rw [UInt8.lt_iff_toNat_lt];exact iff_of_eq (congrArg (· < 64) (readByte i 51 (by omega)))
  have side : s.readU8 (q.ix+42) = (origin msg).side := by
    simp only [origin,List.getElem?_eq_getElem (show 42 < msg.length by omega),Option.getD_some]
    exact i.data 42 (by omega)
  have zone : s.readU16 (q.ix+40) < s.readU16 (dataPtr q.ly+54) ↔
      Wire.read msg 40 2 < Wire.read b.ly.raw.data 54 2 := by
    rw [UInt16.lt_iff_toNat_lt]
    exact iff_of_eq (congr (congrArg Nat.lt (OwnerRead.read16 i 40 (by omega))) (OwnerRead.read16 l 54 (by omega)))
  rw [operation,CohortCloseSource.selected,bind (byteLoad ..),bind (wordLoad ..),bind (wordLoad ..),
    requireStep]
  simp only [Bool.and_eq_true,beq_iff_eq,status,rev]
  rw [bind (wordLoad ..),bind (wordLoad ..),requireStep]
  rw [bind (wordLoad ..),bind (byteLoad ..),bind (byteLoad ..),bind (halfLoad ..),bind (halfLoad ..)]
  simp only [require_ok_iff,Bool.and_eq_true,decide_eq_true_eq,beq_iff_eq,nonce,gen,off,side,zone,
    layout,and_assoc]

end Program.CohortCloseSelected
