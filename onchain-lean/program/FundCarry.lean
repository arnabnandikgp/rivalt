import FundCarryWrite

namespace Program.FundCarry
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundSpec FundSettlement FundFinalPlan FundChunk

variable {s : SvmState} {p fp : Ptr} {a f : Raw}

theorem fields (a f : Raw) (y : Int × Nat) (seq : UInt64) (len : a.data.length = 243)
    (i n : Nat) (fit : i+n ≤ 181) :
    field (FundFinalPlan.risk a f y seq) i n = field a i n := by
  have sz := (overwrite a.data
    (enc 16 (index a f y) ++ encode 8 (epoch a+1) ++ enc 8 (next a f)) 181
    (by simp [enc,width,len])).1
  unfold field FundFinalPlan.risk write64
  rw [ObserveProject.outside _ 230 _ _ (by rw [width,sz,len];decide) (.inl (by omega)),
    ObserveProject.outside _ 181 _ _ (by simp [enc,width,len]) (.inl fit)]

theorem same (a f : Raw) (y : Int × Nat) (seq : UInt64) (len : a.data.length = 243) :
    carry f (FundFinalPlan.risk a f y seq) (next a f) = carry f a (next a f) := by
  have eq := fields a f y seq len
  have w : word (FundFinalPlan.risk a f y seq) 111 = word a 111 :=
    congrArg (fun xs => UInt64.ofNat (decode xs)) (eq 111 8 (by decide))
  unfold carry
  rw [w,eq 135 16 (by decide),eq 127 8 (by decide),eq 79 40 (by decide)]

theorem run (im : BytesAt s p a.data) (len : a.data.length = 243)
    (cfg : BytesAt s fp f.data) (size : f.data.length = 283) (count : Wire.read f.data 63 4 ≤ 32)
    (sep : p.toNat+243 ≤ fp.toNat) (endWord : Ptr) :
    ∃ u, Fund.carry p fp endWord s = .ok () u ∧
      ObserveWrite.Block 283 s u fp (carry f a endWord.toBitVec.toInt).data ∧ u.stackSp = s.stackSp := by
  let k := fp+UInt64.ofNat (offset f)
  let last := s.readU64 (k+72)
  have enough : offset f+88 ≤ 283 := by unfold offset;omega
  have fit := cfg.fits
  have pos : k.toNat = fp.toNat+offset f := u64_add_ofNat_toNat_noWrap (k := offset f) (by omega)
  have seq : s.readU64 (p+111) = word a 111 := OwnerRead.wordAt im 111 (by omega)
  have old : s.readU64 (fp+UInt64.ofNat (offset f+72)) = last := by
    rw [UInt64.ofNat_add,← UInt64.add_assoc];rfl
  have accepted : last.toBitVec.toInt = int f (offset f+72) 8 := by
    rw [← old]
    exact OwnerDelegate.signedRead (read64 cfg _ (by omega))
  have bits : encode 8 last.toNat = field f (offset f+72) 8 := by
    obtain ⟨src,w⟩ := RegisterWrite.slice cfg (offset f+72) 8 (by omega) (by decide)
    rw [← old];exact ObserveRiskWrite.load64 src w
  have test : (s.readU64 (p+111) > 0 && !Fund.signedLess endWord last) =
      (0 < word a 111 && int f (offset f+72) 8 ≤ endWord.toBitVec.toInt) := by
    rw [seq,← accepted]
    apply Bool.eq_iff_iff.mpr
    simp only [Bool.and_eq_true,Bool.not_eq_true',decide_eq_true_eq,gt_iff_lt,
      ← Bool.not_eq_true,FundFresh.less]
    grind
  have parts : Fund.carry p fp endWord s =
      (if 0 < word a 111 && int f (offset f+72) 8 ≤ endWord.toBitVec.toInt then
        FundCarryWrite.save p k last else pure () : SolanaM Unit) s := by
    have addr : Fund.mark fp s = .ok k s := FundContext.mark cfg size count
    simp only [Fund.carry,Bind.bind,SolanaM.bind,addr,loadU64,rawLoadU64]
    change (if s.readU64 (p+111) > 0 && !Fund.signedLess endWord last then
      FundCarryWrite.save p k last else pure () : SolanaM Unit) s = _
    rw [test]
  rw [parts,carry]
  split
  · obtain ⟨u,op,d⟩ := FundCarryWrite.run im len (k := k) (by omega) (by omega) last
    have b := d.write
    unfold ObserveBoundary.boundary at b
    rw [bits] at b
    have length := d.len
    unfold ObserveBoundary.boundary at length
    rw [bits] at length
    exact ⟨u,op,(FundWrite.initial cfg size).step _ (by rw [length];omega)
      (StoreImage.put cfg (offset f) _ (by rw [length];omega) (by rw [length];decide)
        b.data.data b.frame b.quiet),d.level⟩
  · exact ⟨s,rfl,FundWrite.initial cfg size,rfl⟩

end Program.FundCarry
