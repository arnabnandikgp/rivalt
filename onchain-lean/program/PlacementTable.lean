import PlacementExtras
import PlacementFunding

namespace Program.PlacementTable
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectTable (Table input)
open CollectSequence (bind)
open AccountImage (KeyAt keyEq)
variable {s t : SvmState} {first n q pid p idx : Ptr} {xs : List Raw} {x : Raw}
    {k owner : Key}

def Header (x : Raw) (owner : Key) :=
  x.account.writable = true ∧ x.account.program = owner ∧ x.executable = false ∧
  x.data.length = 157 ∧ x.data.take 8 = [103,169,71,192,114,182,83,62] ∧ byte x 8 = 7

theorem position (im : GovernInput.Image (input s) p x) (id : KeyAt s pid owner) :
    PlacementExtras.position p pid s = .ok () t ↔ Header x owner ∧ t = s := by
  have prog : KeyAt s (AccountView.ownerPtr p) x.account.program := im.info.program.bytes.data
  have writable : s.readU8 (p+ABI.accIsWritableOffset) ≠ 0 ↔ x.account.writable = true := im.writable
  have room := im.bytes.fits
  have lo : 0x400000000 ≤ (AccountView.dataPtr p).toNat := im.above
  have width : x.data.length = (UInt64.ofNat x.data.length).toNat := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  have length : s.readU64 (p+ABI.accDataLenOffset) = UInt64.ofNat x.data.length :=
    OwnerAdmission.readLength im.info _ width
  have fit : s.readU64 (p+ABI.accDataLenOffset) = 157 ↔ x.data.length = 157 := by
    rw [length,← UInt64.toNat_inj,← width];rfl
  have head : BytesAt s (AccountView.dataPtr p) x.data := ⟨room,im.bytes.data⟩
  by_cases eq : x.data.length = 157
  · have version : s.readU8 (AccountView.dataPtr p+8) = byte x 8 :=
      AccountImage.asByte head 8 (by omega)
    have tag := AccountImage.tagEq head (by omega) 0x3e53b672c047a967
    simp only [PlacementExtras.position,bind_ok_iff,OwnerContext.one,
      requireWritable_ok_iff,requireKeyEq_ok_iff,AccountView.dataLen,rawLoadU64_ok_iff,loadU64_ok_iff,loadU8_ok_iff,
      require_ok_iff,beq_iff_eq,Header,eq,im.dataAccount,true_and]
    constructor
    · rintro ⟨_,⟨w,rfl⟩,_,⟨o,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨_,rfl⟩,_,_,⟨rfl,rfl⟩,
        _,⟨disc,rfl⟩,_,_,⟨rfl,rfl⟩,v,h⟩
      rw [UInt64.add_zero] at disc
      exact ⟨⟨writable.mp w,(keyEq prog id).mp o,tag.mp disc,version.symm.trans v⟩,h⟩
    · rintro ⟨⟨w,o,disc,v⟩,same⟩
      refine ⟨_,⟨writable.mpr w,rfl⟩,_,⟨(keyEq prog id).mpr o,rfl⟩,_,_,⟨rfl,rfl⟩,
        _,⟨fit.mpr eq,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨?_,rfl⟩,_,_,⟨rfl,rfl⟩,version.trans v,same⟩
      rw [UInt64.add_zero];exact tag.mpr disc
  · simp only [PlacementExtras.position,bind_ok_iff,OwnerContext.one,
      requireWritable_ok_iff,requireKeyEq_ok_iff,AccountView.dataLen,rawLoadU64_ok_iff,loadU64_ok_iff,loadU8_ok_iff,
      require_ok_iff,beq_iff_eq,Header,eq,and_false,false_and,iff_false]
    rintro ⟨_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨v,_⟩,_⟩
    exact eq (fit.mp v)

theorem result (tab : Table s first xs) (size : n.toNat = xs.length)
    (target : KeyAt s q k) (program : KeyAt s pid owner) :
    match RiskWire.lookup xs k with
    | none => PlacementExtras.index first n q pid s = .err 6023 s
    | some row => ∃ i : Ptr, i.toNat < xs.length ∧ xs[i.toNat]? = some row ∧
        ∃ addr, Input.skipAccounts first i s = .ok addr s ∧ GovernInput.Image (input s) addr row ∧
          ∀ j t, PlacementExtras.index first n q pid s = .ok j t ↔
            Header row owner ∧ j = i ∧ t = s := by
  obtain ⟨left,hit,le,post⟩ := CollectSearch.search xs target (CollectTable.entries tab) size
  rw [PlacementExtras.index,bind hit]
  cases eq : RiskWire.lookup xs k with
  | none =>
    rw [eq] at post
    have z : left = 0 := post
    rw [z];rfl
  | some row =>
    rw [eq] at post
    obtain ⟨nz,item,_⟩ := post
    have idx : (n-left).toNat < xs.length := by
      rw [UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr le)]
      omega
    obtain ⟨addr,skip,view⟩ := CollectTable.read tab item
    have ok : (left != 0 && left <= n) = true := by
      rw [Bool.and_eq_true,bne_iff_ne,decide_eq_true_eq]
      exact ⟨by rw [ne_eq,← UInt64.toNat_inj,UInt64.toNat_zero];omega,
        UInt64.le_iff_toNat_le.mpr le⟩
    have pass : SolanaM.require (left != 0 && left <= n) 6023 s = .ok () s := by
      rw [ok];rfl
    refine ⟨n-left,idx,item,addr,skip,view,?_⟩
    intro j t
    rw [bind pass,bind skip,bind_ok_iff,OwnerContext.one]
    simp only [position view program,pure_ok_iff]
    constructor
    · rintro ⟨_,⟨yes,rfl⟩,same,last⟩;exact ⟨yes,same,last⟩
    · rintro ⟨yes,same,last⟩;exact ⟨s,⟨yes,rfl⟩,same,last⟩

end Program.PlacementTable
