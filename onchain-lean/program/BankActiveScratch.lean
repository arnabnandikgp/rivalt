import BankActiveFront

namespace Program.BankActiveScratch
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open Governance OwnerEvents BankWire BankAuthority BankTable BankActivePost
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {keys : Nat → Key} {i j n : Nat}
open BankActiveInput GovernInput GovernCheck
variable {used : Nat} {w : SvmState}
open BankObserved OwnerScratch GovernLookup
variable {q pid d m code : Ptr}

theorem riskKeyFrame (space : 112 ≤ s.stackSp.toNat)
    (ok : riskKey d m p pid s = .ok () t) : Frame s t 112 := by
  let buf := s.stackSp-112
  have top : buf.toNat + 112 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (112:Ptr).toNat = 112 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have name := writeWord start 64 0x616e735f6b736972 (by change buf.toNat+64+8 ≤ _;omega)
  have full := writeByte name 72 112 (by change buf.toNat+72+1 ≤ _;omega)
  have f0 := writePair full 0 (buf+64) 9 (by change buf.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (AccountView.dataPtr d+10) 2 (by change buf.toNat+16+16 ≤ _;omega)
  have f2 := writePair f1 32 (AccountView.dataPtr m+42) 4 (by change buf.toNat+32+16 ≤ _;omega)
  have f3 := writePair f2 48 (AccountView.dataPtr p+9) 1 (by change buf.toNat+48+16 ≤ _;omega)
  have quiet : traceOf (riskArgs s d m p) = traceOf s := by
    simp only [riskArgs,pairTrace,byteTrace,wordTrace]
    rfl
  exact BankScratch.finish (q := p) (pid := pid) (count := 4) (off := 80) f3 top (by decide) quiet ok

open ActivateInsurance

theorem insuranceKeyFrame (space : 88 ≤ s.stackSp.toNat)
    (ok : insKey m p pid s = .ok () t) : Frame s t 88 := by
  let buf := s.stackSp-88
  have top : buf.toNat + 88 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (88:Ptr).toNat = 88 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have name := RegisterLookup.writeFour start 48 0x736e69 (by change buf.toNat+48+4 ≤ _;omega)
  have f0 := writePair name 0 (buf+48) 3 (by change buf.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (AccountView.dataPtr m+42) 4 (by change buf.toNat+16+16 ≤ _;omega)
  have f2 := writePair f1 32 (AccountView.dataPtr p+9) 1 (by change buf.toNat+32+16 ≤ _;omega)
  have quiet : traceOf (insArgs s m p) = traceOf s := by
    simp only [insArgs,pairTrace,RegisterLookup.fourTrace]
    rfl
  exact BankScratch.finish (q := p) (pid := pid) (count := 3) (off := 56) f2 top (by decide) quiet ok

open RegisterLookup

theorem layoutKeyFrame (space : 96 ≤ s.stackSp.toNat)
    (ok : layoutKey p pid s = .ok () t) : Frame s t 96 := by
  let a := AccountView.dataPtr p
  let buf := s.stackSp-96
  have top : buf.toNat + 96 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (96:Ptr).toNat = 96 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have f0 := writeWord start 48 0x79616c5f6b736972 (by change buf.toNat+48+8 ≤ _;omega)
  have f1 := writeFour f0 56 0x74756f (by change buf.toNat+56+4 ≤ _;omega)
  have f2 := writePair f1 0 (buf+48) 11 (by change buf.toNat+0+16 ≤ _;omega)
  have f3 := writePair f2 16 (a+42) 4 (by change buf.toNat+16+16 ≤ _;omega)
  have f4 := writePair f3 32 (a+9) 1 (by change buf.toNat+32+16 ≤ _;omega)
  have quiet : traceOf (layoutArgs s p) = traceOf s := by
    simp only [layoutArgs,pairTrace,wordTrace,fourTrace]
    rfl
  exact BankScratch.finish (q := p) (pid := pid) (count := 3) (off := 64) f4 top (by decide) quiet ok

end Program.BankActiveScratch
