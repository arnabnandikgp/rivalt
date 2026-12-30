import BankCashScan

namespace Program.BankCashCheck
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankCashWire
variable {n cursor : Ptr}
open OwnerScratch
variable {q pid d o : Ptr}

theorem marginScratch (room : 104 ≤ s.stackSp.toNat)
    (addr : OwnerEntry.marginAddress o q pid s = .ok () t) : Frame s t 104 := by
  have f := marginFrame s t o q pid room addr
  refine ⟨?_,f.keep,?_⟩
  · rw [f.sp,u64_sub_toNat_noWrap (by exact room),show (104:UInt64).toNat = 104 by rfl]
    omega
  · have key : checkKey (s.stackSp-104) 4 pid 72
        (AccountView.keyPtr q) (marginArgs s o q) = .ok () t := addr
    rw [OwnerEvents.checkedAddress key]
    simp only [marginArgs,pairTrace,wordTrace]
    rfl

theorem margin (room : 104 ≤ s.stackSp.toNat) (ok : Owner.requireMargin o q pid code s = .ok () t) :
    Checked s q pid 1698 ∧ Frame s t 104 := by
  rw [OwnerEntry.marginParts] at ok
  simp only [bind_ok_iff,OwnerContext.one,OwnerEntry.marginHeader,OwnerEntry.marginLive,Owner.check,
    requireNonDup_ok_iff,requireWritable_ok_iff,requireKeyEq_ok_iff,AccountView.dataLen,
    loadU64,rawLoadU64,loadU32,rawLoadU32,loadU8,rawLoadU8,SvmStep.ok.injEq,require_ok_iff,beq_iff_eq] at ok
  obtain ⟨_,⟨_,⟨marker,rfl⟩,_,⟨_,rfl⟩,_,⟨owner,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨size,rfl⟩,
    _,_,⟨rfl,rfl⟩,_,⟨_,rfl⟩,_,rfl⟩,_,addr,_,_,⟨rfl,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨_,rfl⟩,
    _,_,⟨rfl,rfl⟩,_,rfl⟩ := ok
  exact ⟨⟨marker,owner,size⟩,marginScratch room addr⟩

theorem ledgerScratch (room : 104 ≤ s.stackSp.toNat)
    (last : CashLedgerGate.verify q d pid s = .ok () t) : Frame s t 104 := by
  let buf := s.stackSp-104
  have top : buf.toNat+104 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact room),show (104:Ptr).toNat = 104 by rfl];omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have name := RegisterLookup.writeFour start 64 0x68736163 (by change buf.toNat+64+4 ≤ _;omega)
  have f0 := writePair name 0 (buf+64) 4 (by change buf.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (AccountView.dataPtr d+10) 2 (by change buf.toNat+16+16 ≤ _;omega)
  have f2 := writePair f1 32 (AccountView.dataPtr q+42) 2 (by change buf.toNat+32+16 ≤ _;omega)
  have f3 := writePair f2 48 (AccountView.dataPtr q+9) 1 (by change buf.toNat+48+16 ≤ _;omega)
  have quiet : traceOf (CashLedgerGate.args s q d) = traceOf s := by
    simp only [CashLedgerGate.args,pairTrace,shortTrace];rfl
  exact BankScratch.finish (q := q) (pid := pid) (count := 4) (off := 72)
    f3 top (by decide) quiet last

theorem ledger (room : 104 ≤ s.stackSp.toNat) (ok : Cash.ledgerRecord q d pid s = .ok () t) :
    Checked s q pid 76 ∧ Frame s t 104 := by
  have parts : Cash.ledgerRecord q d pid = (do
      CashLedgerGate.inspect q d pid
      CashLedgerGate.verify q d pid) := by
    simp only [CashLedgerGate.inspect,CashLedgerGate.verify,GovernRole.assoc]
    rfl
  rw [parts,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨_,first,last⟩ := ok
  simp only [CashLedgerGate.inspect,bind_ok_iff,OwnerContext.one,requireWritable_ok_iff,
    requireKeyEq_ok_iff,Owner.check,require_ok_iff,loadU16,rawLoadU16,SvmStep.ok.injEq] at first
  obtain ⟨_,head,_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,_,⟨rfl,rfl⟩,_,rfl⟩ := first
  obtain ⟨checked,rfl⟩ := BankObserved.header head
  exact ⟨checked,ledgerScratch room last⟩

end Program.BankCashCheck
