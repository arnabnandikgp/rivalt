import CashSlices

namespace Program.CashVaultSigner
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck CashAccountsRead CashEntry CashDecoded CashPlan CashReload CashRoute CashReturn CashEffects CashPacket CpiInvokeAuto CashStage EventBuffer CashSigner CashSlices

/-! Recover the four referenced slices as they appear at the time of
the call, after the 344-byte packet has been built. -/
def Signer (u : SvmState) (g : Ptr) (d : Raw) :=
  ∃ q : Ptr, g ≠ 0 ∧ q ≠ 0 ∧ u.readU64 g = q ∧ u.readU64 (g+8) = 4 ∧
    decodeSignerSeedGroup u.mem q 4 = some (CashSlices.bytes d)

variable {s u : SvmState} {a : Raw} {d : Ptr}

theorem table (room : 96 < s.stackSp.toNat) (hi : s.stackSp.toNat ≤ d.toNat)
    (im : BytesAt s d a.data) (sz : a.data.length = 82)
    (keep : ∀ j : Ptr, (base s).toNat ≤ j.toNat → u.mem j = (stage s d).mem j) :
    Signer u (group s) a := by
  have size := built room
  have cap := s.stackSp.toNat_lt
  have data := im.fits
  rw [sz] at data
  have pos : (base s+16).toNat = (base s).toNat+16 :=
    u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  have addr : (group s).toNat = (base s+16).toNat+64 :=
    u64_add_ofNat_toNat_noWrap (k := 64) (by omega)
  have ten : (d+10).toNat = d.toNat+10 := u64_add_ofNat_toNat_noWrap (k := 10) (by omega)
  have shard : (base s+10).toNat = (base s).toNat+10 := u64_add_ofNat_toNat_noWrap (k := 10) (by omega)
  have last : (d+77).toNat = d.toNat+77 := u64_add_ofNat_toNat_noWrap (k := 77) (by omega)
  have clean := frame room d
  have domainImage : BytesAt u d a.data := by
    apply FundEvent.move im
    intro j lo _
    exact (keep _ (by omega)).trans (clean.keep _ (by omega))
  obtain ⟨literal,zero⟩ := CashSlices.name room keep
  have descriptor (i : Nat) (lt : i < 10) :
      u.readU64 (base s+16+UInt64.ofNat (8*i)) =
      (stage s d).readU64 (base s+16+UInt64.ofNat (8*i)) := by
    have inc : (base s+16+UInt64.ofNat (8*i)).toNat = (base s+16).toNat+8*i :=
      u64_add_ofNat_toNat_noWrap (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega) (fun _ x _ => keep _ (by omega))
  obtain ⟨ptr,count,decoded⟩ := FourSeedTable.decode (initial s) u (base s+16)
    (base s) 10 (d+10) 2 (base s+10) 2 (d+77) 1 (by omega)
    ⟨by decide,fun _ => by intro h;rw [h,UInt64.toNat_zero] at size;omega⟩
    ⟨by decide,fun _ => by intro h;rw [h,UInt64.toNat_zero] at ten;omega⟩
    ⟨by decide,fun _ => by intro h;rw [h,UInt64.toNat_zero] at shard;omega⟩
    ⟨by decide,fun _ => by intro h;rw [h,UInt64.toNat_zero] at last;omega⟩ descriptor
  refine ⟨_,?_,?_,ptr,count,?_⟩
  · intro h;rw [h,UInt64.toNat_zero] at addr;omega
  · intro h;rw [h,UInt64.toNat_zero] at pos;omega
  · simp only [FourSeedTable.payload,show (10:Ptr).toNat = 10 by rfl,
      show (2:Ptr).toNat = 2 by rfl,show (1:Ptr).toNat = 1 by rfl,
      literal,zero,CashSlices.domain domainImage sz,CashSlices.bump domainImage sz,
      List.append_nil] at decoded
    exact decoded

end Program.CashVaultSigner
