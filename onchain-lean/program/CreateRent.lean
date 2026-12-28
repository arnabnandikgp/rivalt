import Create
import Venue.Rent
import GovernCommit

namespace Program.CreateRent
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerEvents GovernInput

/-! Derive the payment from the actual sysvar loads and relate the
bounded machine product to both the bank and the host rent schedule. -/

def schedule (r : RentSysvar) : Rent.Schedule :=
  ⟨128*r.lamportsPerByteYear.toNat,r.lamportsPerByteYear.toNat⟩

def Supported (r : RentSysvar) (space : UInt64) : Prop :=
  r.exemptionThresholdBits = 0x3ff0000000000000 ∧ 0 < r.lamportsPerByteYear ∧
  space ≤ 10240 ∧ r.lamportsPerByteYear ≤ 0x1fffffffffffff / 10368

theorem amount {r : RentSysvar} {space : UInt64} (ok : Supported r space) :
    let debit := (space+128)*r.lamportsPerByteYear
    debit.toNat = rentExemptMinBalance r space.toNat ∧
    debit.toNat = Rent.minimum (schedule r) space.toNat ∧ debit.toNat < 2^53 := by
  obtain ⟨one,_,size,price⟩ := ok
  have bound : space.toNat ≤ 10240 := UInt64.le_iff_toNat_le.mp size
  have upper : r.lamportsPerByteYear.toNat ≤ 0x1fffffffffffff / 10368 :=
    UInt64.le_iff_toNat_le.mp price
  have small : (128+space.toNat)*r.lamportsPerByteYear.toNat < 2^53 := by
    apply Nat.lt_of_le_of_lt (Nat.mul_le_mul (show 128+space.toNat ≤ 10368 by omega) upper)
    decide
  have eq : ((space+128)*r.lamportsPerByteYear).toNat =
      (128+space.toNat)*r.lamportsPerByteYear.toNat := by
    rw [UInt64.toNat_mul,UInt64.toNat_add,show (128:Ptr).toNat = 128 by rfl,
      Nat.mod_eq_of_lt (by omega : space.toNat+128 < 2^64),Nat.add_comm space.toNat,
      Nat.mod_eq_of_lt (by omega)]
  dsimp only
  rw [eq,rentExemptMinBalance_threshold_one _ _ one small]
  exact ⟨rfl,by simp [Rent.minimum,schedule,Nat.add_mul,Nat.mul_comm],small⟩

structure Layout (s : SvmState) : Prop where
  room : 24 < s.stackSp.toNat
  below : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  aligned : s.stackSp.toNat % 8 = 0

def Outcome (s : SvmState) (space : UInt64) (step : SvmStep UInt64) : Prop :=
  match step with
  | .err code t => ¬Supported s.rent space ∧ code = Err.invalidAccountData ∧ Frame s t 24
  | .ok debit t => Supported s.rent space ∧ Frame s t 24 ∧
      debit.toNat = rentExemptMinBalance s.rent space.toNat ∧
      debit.toNat = Rent.minimum (schedule s.rent) space.toNat ∧ debit.toNat < 2^53

theorem payment {s : SvmState} (layout : Layout s) (space : UInt64) :
    Outcome s space (Create.rent space s) := by
  let p := s.stackSp-24
  let start := {s with stackSp := p}
  obtain ⟨room,upper,aligned⟩ := layout
  have pos : p.toNat+24 = s.stackSp.toNat := by
    unfold p
    rw [u64_sub_toNat_noWrap (by change 24 ≤ _;omega),show (24:Ptr).toNat = 24 by rfl]
    omega
  have nz : p ≠ 0 := by intro h;rw [h,UInt64.toNat_zero] at pos;omega
  have low : p.toNat < ACC_MEM_LO.toNat := by omega
  have align : p.toNat % 8 = 0 := by omega
  obtain ⟨t,call,_,rate,threshold,_,_,keep⟩ := (sysGetRent_spec p start).2 nz low align
  have same : t = start.writeBytes p start.rent.toBytes := by
    simp [sysGetRent,nz,Nat.not_le.mpr low,align] at call
    exact call.symm
  have frame : Frame s t 24 := by
    refine ⟨?_,fun x h => keep x (.inr (by omega)),?_⟩
    · rw [same];exact pos
    · rw [same];rfl
  have alloc : stackAlloc 24 s = .ok p start := rfl
  change getRent p start = .ok 0 t at call
  change t.readU64 p = s.rent.lamportsPerByteYear at rate
  change t.readU64 (p+8) = s.rent.exemptionThresholdBits at threshold
  simp only [Create.rent,Bind.bind,SolanaM.bind,alloc,call,Owner.check,SolanaM.require,
    beq_self_eq_true,ite_true,SolanaM.pure,loadU64,rawLoadU64,UInt64.add_zero,rate,threshold,
    Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq]
  by_cases rateOk : s.rent.exemptionThresholdBits = 0x3ff0000000000000 ∧
      s.rent.lamportsPerByteYear > 0
  case neg =>
    rw [ite_eq_right rateOk]
    exact ⟨fun h => rateOk ⟨h.1,h.2.1⟩,rfl,frame⟩
  rw [ite_eq_left rateOk]
  by_cases sizeOk : space ≤ 10240 ∧ s.rent.lamportsPerByteYear ≤ 0x1fffffffffffff / 10368
  · rw [ite_eq_left sizeOk]
    have h : Supported s.rent space := ⟨rateOk.1,rateOk.2,sizeOk⟩
    exact ⟨h,frame,amount h⟩
  rw [ite_eq_right sizeOk]
  exact ⟨fun h => sizeOk h.2.2,rfl,frame⟩

end Program.CreateRent
