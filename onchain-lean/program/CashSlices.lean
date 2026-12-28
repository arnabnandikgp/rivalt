import CashSigner

namespace Program.CashSlices
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck CashAccountsRead CashEntry CashDecoded CashPlan CashReload CashRoute CashReturn CashEffects CashPacket CpiInvokeAuto CashStage EventBuffer CashSigner

variable {s t : SvmState} {d : Ptr} {y : Raw}

theorem domain (h : BytesAt s d y.data) (sz : y.data.length = 82) :
    memReadBytes s.mem (d+10) 2 = encode 2 (CashPrincipal.id y).toNat := by
  have n : ((y.data.drop 10).take 2).length = 2 := by simp [sz]
  have eq : Output.Span s (d+10) ((y.data.drop 10).take 2) :=
    Output.slice h 10 2 (fun i _ => by rw [UInt64.ofNat_add,← UInt64.add_assoc];rfl)
  have b := CashCall.readSpan eq
  obtain ⟨small,back⟩ := Output.recover ((y.data.drop 10).take 2)
  rw [n] at b small back
  rw [b,CashPrincipal.id,Wire.read,UInt16.toNat_ofNat',Nat.mod_eq_of_lt (by exact small)]
  exact back.symm

theorem bump (h : BytesAt s d y.data) (sz : y.data.length = 82) :
    memReadBytes s.mem (d+77) 1 = [byte y 77] := by
  have eq : s.mem (d+77) = byte y 77 := AccountImage.asByte h 77 (by omega)
  simp only [memReadBytes,eq]

def bytes (a : Raw) : Bytes :=
  literal ++ (encode 2 (CashPrincipal.id a).toNat ++ ([0,0] ++ [byte a 77]))

theorem name (room : 96 < s.stackSp.toNat)
    (after : ∀ j : Ptr, (base s).toNat ≤ j.toNat → t.mem j = (stage s d).mem j) :
    memReadBytes t.mem (base s) 10 = literal ∧ memReadBytes t.mem (base s+10) 2 = [0,0] := by
  have size := built room
  have cap := s.stackSp.toNat_lt
  have pos : (base s+16).toNat = (base s).toNat+16 :=
    u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  have span : Output.Span t (base s) (literal ++ [0,0]) := by
    intro i hi
    have bound : i < 12 := hi
    have off : (base s+UInt64.ofNat i).toNat = (base s).toNat+i :=
      u64_add_ofNat_toNat_noWrap (by omega)
    rw [after _ (by omega)]
    unfold stage
    dsimp only
    rw [FourSeedTable.outside _ _ _ _ _ _ _ _ _ _ _ (by omega) (by omega)]
    exact (header room).bytes i hi
  constructor
  · apply CashCall.readSpan (bs := literal)
    intro i hi
    have hit := span i (by rw [List.length_append];omega)
    rw [List.getElem_append_left hi] at hit
    exact hit
  · apply CashCall.readSpan (bs := [0,0])
    intro i hi
    rw [UInt64.add_assoc,show (10:Ptr) = UInt64.ofNat 10 by rfl,← UInt64.ofNat_add]
    have hit := span (10+i) (by rw [List.length_append];change 10+i < 10+_;omega)
    rw [List.getElem_append_right (by change 10 ≤ 10+i;omega)] at hit
    simpa only [show literal.length = 10 by rfl,Nat.add_sub_cancel_left] using hit

end Program.CashSlices
