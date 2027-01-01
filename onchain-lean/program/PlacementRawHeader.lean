import PlacementBankEntry
import BankObservationInputs
import BankActiveChecks

namespace Program.PlacementRawHeader
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput BankObserved
open AccountView (keyPtr dataPtr)
variable {s t u : SvmState} {q d m pid src size tag : Ptr} {name : UInt32}
open OwnerScratch

theorem seed (space : 88 ≤ s.stackSp.toNat)
    (ok : PlacementSeed.check name src q pid s = .ok () t) : Frame s t 88 := by
  let buf := s.stackSp-88
  have top : buf.toNat + 88 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (88:Ptr).toNat = 88 by rfl];omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have initial := RegisterLookup.writeFour start 48 name (by change buf.toNat+48+4 ≤ _;omega)
  have a := writePair initial 0 (buf+48) 4 (by change buf.toNat+0+16 ≤ _;omega)
  have b := writePair a 16 src 32 (by change buf.toNat+16+16 ≤ _;omega)
  have c := writePair b 32 (dataPtr q+9) 1 (by change buf.toNat+32+16 ≤ _;omega)
  have stable : traceOf (PlacementSeed.args s name src q) = traceOf s := by
    simp only [PlacementSeed.args,pairTrace,RegisterLookup.fourTrace];rfl
  exact BankScratch.finish (q:=q) (pid:=pid) (count:=3) (off:=56) c top (by decide) stable ok

theorem header (ok : FirmPublish.header q pid size tag s = .ok () t) :
    Checked s q pid size ∧ t = s := by
  simp [FirmPublish.header,Owner.check,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    requireKeyEq_ok_iff,require_ok_iff,AccountView.dataLen,loadU64,rawLoadU64,and_assoc] at ok
  exact ⟨⟨ok.1,ok.2.1,ok.2.2.1⟩,ok.2.2.2.2⟩

theorem signing (space : 88 ≤ s.stackSp.toNat)
    (ok : PlacementHeaders.signing d q pid s = .ok () t) :
    Checked s q pid 76 ∧ Frame s t 88 := by
  have parts : PlacementHeaders.signing d q pid =
      (Govern.record q pid 76 0x639d0f8ee9227462 6002 >>= fun _ =>
       PlacementSeed.check 0x6e676973 (keyPtr d) q pid >>= fun _ => PlacementSigning.final d q) := by
    simp only [PlacementSeed.check,GovernRole.assoc]
    rfl
  rw [parts] at ok
  simp only [bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨_,head,v,lookup,tail⟩ := ok
  obtain ⟨record,rfl⟩ := BankObserved.header head
  have same : t = v := by
    simp [PlacementSigning.final,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,
      loadU16,rawLoadU16,require_ok_iff,and_assoc] at tail
    exact tail.2.1
  subst t
  exact ⟨record,seed space lookup⟩

end Program.PlacementRawHeader
