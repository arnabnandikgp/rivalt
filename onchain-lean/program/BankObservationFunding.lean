import BankObservationInputs

namespace Program.BankObservationFunding
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents GovernInput GovernCheck BankWire BankTable BankAuthority ObserveMarkRoute
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {lookup : Derive} {i j n used : Nat}
open BankObserved OwnerScratch GovernLookup
variable {q pid d m st a code : Ptr} {profile : UInt8} {keys : Nat → Key}

open ObserveFundRead

theorem fundKeyFrame (space : 88 ≤ s.stackSp.toNat)
    (ok : fundKey m p pid s = .ok () t) : Frame s t 88 := by
  let buf := s.stackSp-88
  have top : buf.toNat + 88 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (88:Ptr).toNat = 88 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have name := RegisterLookup.writeFour start 48 0x646e7566 (by change buf.toNat+48+4 ≤ _;omega)
  have f0 := writePair name 0 (buf+48) 4 (by change buf.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (AccountView.dataPtr m+42) 4 (by change buf.toNat+16+16 ≤ _;omega)
  have f2 := writePair f1 32 (AccountView.dataPtr p+9) 1 (by change buf.toNat+32+16 ≤ _;omega)
  have quiet : traceOf (fundArgs s m p) = traceOf s := by
    simp only [fundArgs,pairTrace,RegisterLookup.fourTrace]
    rfl
  exact BankScratch.finish (q := p) (pid := pid) (count := 3) (off := 56) f2 top (by decide) quiet ok

theorem checked (room : 88 ≤ s.stackSp.toNat)
    (ok : Observe.funding m p pid s = .ok () t) : Checked s p pid 283 ∧ Frame s t 88 := by
  have parts : Observe.funding m p pid =
      (ObserveFundRead.check m p pid >>= fun _ => fundKey m p pid >>= fun _ => limits (AccountView.dataPtr p)) := by
    simp only [ObserveFundRead.check,fundKey,GovernRole.assoc]
    rfl
  rw [parts] at ok
  simp only [ObserveFundRead.check,bind_ok_iff,OwnerContext.one,requireWritable_ok_iff,requireKeyEq_ok_iff] at ok
  obtain ⟨u,⟨b,record,c,⟨_,eq1⟩,_,eq2⟩,v,key,tail⟩ := ok
  subst u c
  obtain ⟨check,rfl⟩ := BankObserved.header record
  have same : t = v := by
    simp [limits,bind_ok_iff,Owner.check,require_ok_iff] at tail
    grind
  subst t
  exact ⟨check,fundKeyFrame room key⟩

end Program.BankObservationFunding
