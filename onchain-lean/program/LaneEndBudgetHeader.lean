import LaneEndReleaseLog

namespace Program.LaneEndBudgetHeader
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts Governance EventBuffer FundBuffer
variable {b r m p : Ptr} {xs ys : Bytes} {cap n : Nat}

abbrev tag : Ptr := 0xb662c603ab6b79d6

def writeSlot (p : Ptr) : SolanaM Unit := do
  storeU64 (p+16) 9 (← getClockSlot)

theorem clock (room : 224 < s.stackSp.toNat) (under : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
    (aligned : s.stackSp.toNat % 8 = 0) :
    let q := s.stackSp-184
    ∃ t u, header 184 166 tag s = .ok q t ∧ writeSlot q t = .ok () u ∧
      Prefix 184 s u q (headerBytes q 166 tag ++ encode 8 s.slot.toNat) 17 := by
  intro q
  obtain ⟨v,op,pre⟩ := startHeader s 184 166 tag (by decide) (by decide) (by change 184 ≤ _;omega)
  have depth : v.stackSp = q := by
    simp only [header,Owner.seed,Bind.bind,SolanaM.bind,stackAlloc,rawStackAlloc,
      storeU64,rawStoreU64,storeU8,rawStoreU8,Pure.pure,SolanaM.pure] at op
    cases op
    rfl
  have level : v.stackSp.toNat + 184 = s.stackSp.toNat := by
    rw [depth]
    unfold q
    rw [u64_sub_toNat_noWrap (by change 184 ≤ _;omega),show (184:Ptr).toNat = 184 by rfl]
    omega
  have before : Prefix 184 s v v.stackSp (headerBytes q 166 tag) 9 := by rw [depth];exact pre
  obtain ⟨clk,frame⟩ := clockAt (cap:=184) room under aligned (by decide) (by decide)
    before.frame level (by rw [before.length];decide)
  rw [depth] at frame
  have now : Prefix 184 s (OwnerClock.stamp v) q (headerBytes q 166 tag) 9 := ⟨frame,pre.length⟩
  obtain ⟨u,out,packed⟩ := LaneEndEventWord.putWord now s.slot
  refine ⟨v,u,op,?_,packed⟩
  unfold writeSlot
  exact (MakerClock.bind clk _).trans out

theorem flag {lane : Raw} (pre : Prefix 184 s t b xs 133)
    (src : Source s p lane.data) (len : lane.data.length = 191) :
    ∃ post, (do storeU8 (b+16) 133 (← loadU8 p 190)) t = .ok () post ∧
      Prefix 184 s post b (xs ++ [byte lane 190]) 134 := by
  have above : s.stackSp.toNat ≤ (p+190).toNat := by
    have bound := src.image.fits
    have hi := src.above
    have off : (p+190).toNat = p.toNat+190 := u64_add_ofNat_toNat_noWrap (k:=190) (by omega)
    rw [off]
    omega
  have value : t.readU8 (p+190) = byte lane 190 :=
    (pre.frame.keeps _ above).trans (AccountImage.asByte src.image 190 (by omega))
  obtain ⟨u,op,h⟩ := LaneEndEventWord.putByte pre (byte lane 190)
  refine ⟨u,?_,h⟩
  simp only [Bind.bind,SolanaM.bind,loadU8,rawLoadU8,value]
  exact op

end Program.LaneEndBudgetHeader
