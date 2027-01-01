import CancelSearchRead

namespace Program.CancelSearchResult
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlaceIndex (market count)
open CancelSearchRule (lookup)
open CollectSequence (bind)
variable {s t : SvmState} {p k r o : Ptr} {ma rec row : Raw} {wanted : UInt32}

structure Input (s : SvmState) (p k r : Ptr) (ma rec : Raw) : Prop where
  margin : BytesAt s p ma.data
  address : AccountImage.KeyAt s k ma.account.key
  record : BytesAt s r rec.data
  wide : 1690 ≤ ma.data.length
  len : 82 ≤ rec.data.length
  cap : count ma ≤ 16

abbrev Linked (ma rec : Raw) := key rec 10 = ma.account.key ∧ byte rec 81 = 0

def outcome (s : SvmState) (ma rec : Raw) (id : Nat) (output : Nat → Ptr) : SvmStep Ptr :=
  if Linked ma rec then
    match lookup ma id with
    | none => .err 6027 s
    | some j => .ok (output j) s
  else .err 6023 s

variable (h : Input s p k r ma rec)
include h

theorem index :
    CancelSearch.index p k r wanted s = outcome s ma rec wanted.toNat UInt64.ofNat := by
  have linked : pubkeyEq (r+10) k s = .ok (key rec 10 == ma.account.key) s :=
    FundReportInput.same (AccountImage.asKey h.record 10 (by have := h.len;omega)) h.address
  have flag : s.readU8 (r+81) = byte rec 81 := AccountImage.asByte h.record 81 h.len
  have n : (s.readU32 (p+150)).toUInt64.toNat = count ma := by
    rw [UInt32.toNat_toUInt64]
    exact read32 h.margin 150 (by have := h.wide;omega)
  have small : (s.readU32 (p+150)).toUInt64.toNat ≤ 16 := n ▸ h.cap
  have yes : SolanaM.require ((s.readU32 (p+150)).toUInt64 <= 16) 6099 s = .ok () s :=
    (require_ok_iff ..).mpr ⟨decide_eq_true (UInt64.le_iff_toNat_le.mpr small),rfl⟩
  rw [CancelSearch.index,bind linked,bind (RouteRule.byteLoad ..),flag,outcome]
  by_cases good : Linked ma rec
  · have ok : SolanaM.require ((key rec 10 == ma.account.key) && (byte rec 81 == 0)) 6023 s =
        .ok () s := (require_ok_iff ..).mpr ⟨by rw [Bool.and_eq_true,beq_iff_eq,beq_iff_eq];exact good,rfl⟩
    rw [ite_eq_left good,bind ok,bind (RouteRule.intLoad ..),bind yes,
      CancelSearchRead.run h.margin h.wide (by rw [UInt64.toNat_zero,Nat.zero_add];exact small),
      n,UInt64.toNat_zero]
    rfl
  · rw [ite_eq_right good,CollectSequence.refused (show
        SolanaM.require ((key rec 10 == ma.account.key) && (byte rec 81 == 0)) 6023 s =
        .err 6023 s by
      simp only [SolanaM.require,Bool.and_eq_true,beq_iff_eq]
      rw [ite_eq_right good];rfl)]

theorem select (im : BytesAt s o row.data) (len : 152 ≤ row.data.length) :
    CancelSearch.select p k r o s =
      outcome s ma rec (read row.data 148 4) (PlacementMarketMove.slot p) := by
  have id : (s.readU32 (o+148)).toNat = read row.data 148 4 := read32 im 148 len
  rw [CancelSearch.select,bind (RouteRule.intLoad ..)]
  simp only [Bind.bind,SolanaM.bind,index h,id,outcome]
  by_cases yes : Linked ma rec
  · simp only [ite_eq_left yes]
    cases lookup ma (read row.data 148 4) with
    | none => rfl
    | some j => exact congrArg (fun ptr => SvmStep.ok ptr s) (CancelSearchRead.offset p j)
  · simp only [ite_eq_right yes]

end Program.CancelSearchResult
