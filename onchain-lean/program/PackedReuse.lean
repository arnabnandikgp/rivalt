import PackedTarget

namespace Program.PackedReuse
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PackedRule (offset candidates terms orderId belongs)
open PackedBytes (atOffset)
open OrderRule (Active)
variable {s t : SvmState} {p i id out : Ptr} {page : Raw}

theorem creation (im : BytesAt s p page.data) (len : page.data.length = 6349)
    (ok : PackedPick.pick p i id true s = .ok out t) :
    (Active page).testBit i.toNat = false ∧ out = 0 ∧ t = s ∧
      (PackedBlank.Zero page.data (offset i.toNat) 390 ∨
        (2 ≤ PackedChoice.status page i.toNat ∧ PackedChoice.status page i.toNat ≤ 4 ∧
         (orderId page i.toNat).toNat < id.toNat)) := by
  obtain ⟨_,accepted,eq,same⟩ := (PackedTarget.pick im len).mp ok
  dsimp only [PackedTarget.Accepted] at accepted
  split at accepted
  · exact ⟨accepted.1,eq,same,.inl accepted.2.1⟩
  · obtain ⟨_,_,⟨lo,hi,live⟩,choice⟩ := accepted
    change PackedChoice.status page i.toNat ≠ 1 ∧ _ at choice
    have dead := beq_eq_false_iff_ne.mpr choice.1
    refine ⟨live.symm.trans dead,eq,same,.inr ⟨?_,hi,choice.2⟩⟩
    have ne := choice.1
    rw [ne_eq,← UInt8.toNat_inj] at ne
    rw [UInt8.le_iff_toNat_le] at lo ⊢
    simp only [show (1:UInt8).toNat = 1 by rfl,show (2:UInt8).toNat = 2 by rfl] at lo ne ⊢
    omega

theorem lookup (im : BytesAt s p page.data) (len : page.data.length = 6349)
    (ok : PackedPick.pick p i id false s = .ok out t) :
    orderId page i.toNat = id ∧ belongs page i.toNat ∧
      (PackedChoice.status page i.toNat = 1 ↔ (Active page).testBit i.toNat = true) ∧
      out = atOffset p (terms page i.toNat) ∧
      p.toNat+offset i.toNat+201 ≤ out.toNat ∧
      out.toNat+57 ≤ p.toNat+offset i.toNat+390 ∧ t = s := by
  obtain ⟨loc,accepted,eq,same⟩ := (PackedTarget.pick im len).mp ok
  dsimp only [PackedTarget.Accepted] at accepted
  split at accepted
  · have := accepted.2.2;contradiction
  · obtain ⟨format,owned,⟨_,_,live⟩,choice⟩ := accepted
    have count := format.2.2.2.2.2
    have idx := loc.2.1
    have room := im.fits
    have bound : offset i.toNat + 390 ≤ page.data.length := by unfold offset;omega
    change out = atOffset p (terms page i.toNat) at eq
    have addr : out.toNat = p.toNat+terms page i.toNat := by
      rw [eq,atOffset,u64_add_ofNat_toNat_noWrap (by unfold terms;omega)]
    refine ⟨choice,owned,?_,eq,?_,?_,same⟩
    · rw [← live,beq_iff_eq]
    · unfold terms at addr;omega
    · unfold terms at addr;omega

end Program.PackedReuse
