import BankSetupSpace
import CollectCall

namespace Program.BankSetupSearch
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open OwnerScratch CreateBank CreateSingle
variable {g d sys pid count space : Ptr} {o a y : Raw} {seeds : List Bytes}

theorem rentBytes (s : SvmState) (p : Ptr) (bs : Bytes) : (s.writeBytes p bs).rent = s.rent := by
  induction bs generalizing s p with
  | nil => rfl
  | cons _ _ ih => rw [SvmState.writeBytes,ih];rfl

theorem schedule {out bump : Ptr} (ok : tryFindProgramAddress p count pid out bump s = .ok 0 t) :
    t.rent = s.rent := by
  unfold tryFindProgramAddress sysTryFindProgramAddress at ok
  split at ok
  · cases ok
  split at ok
  · cases ok
  split at ok
  · cases ok
  rename_i input _ _
  unfold tryFindPdaDecoded at ok
  dsimp only at ok
  cases ret : tryFindPda input (s.readBytes pid 32) with
  | none => rw [ret] at ok;cases ok
  | some pair =>
    obtain ⟨digest,b⟩ := pair
    rw [ret] at ok
    dsimp only [applyPdaResult] at ok
    split at ok
    · cases ok
    · cases ok;exact rentBytes ..

abbrev base (s : SvmState) := s.stackSp - 160

theorem level (room : 160 ≤ s.stackSp.toNat) : (base s).toNat+160 = s.stackSp.toNat := by
  unfold base
  rw [u64_sub_toNat_noWrap (by exact room),show (160:Ptr).toNat = 160 by rfl]
  omega

structure Scratch (s t : SvmState) : Prop where
  room : 160 ≤ s.stackSp.toNat
  keep : Below s t (base s)
  rent : t.rent = s.rent

theorem risk (room : 160 ≤ s.stackSp.toNat) (x : ObserveRiskRoute.Slots) :
    Scratch s (ObserveRiskRoute.args x s) := by
  have top := level room
  have start : Below s {s with stackSp := base s} (base s) := ⟨rfl,fun _ _ => rfl⟩
  have word := writeWord start 145 0x616e735f6b736972 (by change (base s).toNat+145+8 ≤ _;omega)
  have name := GovernLookup.writeByte word 153 112 (by change (base s).toNat+153+1 ≤ _;omega)
  have first := writePair name 0 (base s+145) 9 (by change (base s).toNat+0+16 ≤ _;omega)
  have dom := writePair first 16 (AccountView.dataPtr x.d+10) 2 (by change (base s).toNat+16+16 ≤ _;omega)
  exact ⟨room,writePair dom 32 (AccountView.dataPtr x.m+42) 4 (by change (base s).toNat+32+16 ≤ _;omega),rfl⟩

theorem funding (room : 160 ≤ s.stackSp.toNat) (m : Ptr) (acc : Bool) :
    Scratch s (ObserveFundRecord.args s m acc) := by
  have top := level room
  have start : Below s {s with stackSp := base s} (base s) := ⟨rfl,fun _ _ => rfl⟩
  have word := writeWord start 145 0x6363615f646e7566 (by change (base s).toNat+145+8 ≤ _;omega)
  have first := writePair word 0 (base s+145) (if acc then 8 else 4) (by change (base s).toNat+0+16 ≤ _;omega)
  exact ⟨room,writePair first 16 (AccountView.dataPtr m+42) 4 (by change (base s).toNat+16+16 ≤ _;omega),rfl⟩

theorem preserved (h : Scratch s t) (ok : search t (base s) count pid = .ok 0 u) :
    Below s u (base s) ∧ u.rent = s.rent := by
  have endAt := level h.room
  have hi := s.stackSp.toNat_lt
  have out : (base s+112).toNat = (base s).toNat + 112 :=
    u64_add_ofNat_toNat_noWrap (k := 112) (by omega)
  have bump : (base s+144).toNat = (base s).toNat + 144 :=
    u64_add_ofNat_toNat_noWrap (k := 144) (by omega)
  refine ⟨⟨(tryFindProgramAddress_preservesStackSp _ _ _ _ _ _ _ _ ok).trans h.keep.sp,?_⟩,
    (schedule ok).trans h.rent⟩
  intro j low
  exact (CollectCall.preserved ok (by omega) j (by omega) (by omega)).trans (h.keep.keep j low)

end Program.BankSetupSearch
