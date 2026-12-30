import LaneEndSeen

namespace Program.LaneEndSeenCash
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts GovernInput
open BankTable (descriptor record)
open AccountView (dataPtr keyPtr)
variable {m p l q r f pid a d n len prior atoms : Ptr} {id : Key}
    {xs : List SerializedAccSpec} {i j used : Nat} {k : Bool}
    {e : FirmRule.Env} {find : List Bytes → Option Key}
open LaneEndProbe (Failed readonly)
open LaneEndAliasSeek (Hit)
open LaneEndBankRows (ptr)
variable {v w : SvmState} {sz : Nat} {op : SolanaM Unit}
open LaneEndSeen (Search Seen margin later seen address)
open LaneEndLedgerView (first last)
open LaneEndCashFind (buf)

variable (ctx : Search s t p len n pid xs used e)
include ctx

theorem domain :
    Failed t (first p xs n (ptr p xs 3) pid) ∨
      ∃ d, first p xs n (ptr p xs 3) pid t = .ok d t ∧ Seen s p xs 82 := by
  have ms := ctx.ms
  have name := LaneEndMovementFields.identity (i:=10) (a:=record s p xs 3)
    (m:=ptr p xs 3) (s:=t) ⟨(margin ctx).1,(margin ctx).2⟩ (by omega)
  have keyIm : AccountImage.KeyAt t (ptr p xs 3+10) (key (record s p xs 3) 10) := name.bytes.data
  rcases LaneEndAliasSeek.search ctx.input ctx.frame keyIm (i:=5) (Nat.le_of_eq ctx.size) rfl 6002 with
    missing|⟨a,op,j,lo,hi,orig,_,rfl⟩
  · exact .inl ⟨6002,t,by rw [first,LaneEndCounter.fail missing],rfl⟩
  rcases readonly (LaneEndReads.header (accPtr p xs j) pid 82 0x1b7329923fe7bfa7) t with
    ⟨c,err⟩|⟨d,yes⟩
  · exact .inl ⟨c,t,by rw [first,MakerClock.bind op,err],rfl⟩
  have im := LaneEndWitnessHeader.account ctx.input ctx.frame hi orig
  have valid := (LaneEndWitnessHeader.header im ctx.program (by decide) _ _).mp yes
  exact .inr ⟨d,by rw [first,MakerClock.bind op,yes],seen ctx.input lo hi orig valid.1.2.1⟩

theorem cash (keyIm : AccountImage.KeyAt t q id) :
    Failed t (last p xs n (ptr p xs 3) pid q) ∨
      ∃ l, last p xs n (ptr p xs 3) pid q t = .ok l t ∧ Seen s p xs 76 := by
  rcases LaneEndAliasSeek.search ctx.input ctx.frame keyIm (i:=5) (Nat.le_of_eq ctx.size) rfl 6013 with
    missing|⟨a,op,j,lo,hi,orig,_,rfl⟩
  · exact .inl ⟨6013,t,by rw [last,LaneEndCounter.fail missing],rfl⟩
  rcases readonly (LaneEndCashRow.loadRow (ptr p xs 3) (accPtr p xs j) pid) t with
    ⟨c,err⟩|⟨l,yes⟩
  · exact .inl ⟨c,t,by rw [last,MakerClock.bind op,err],rfl⟩
  have view := LaneEndWitnessHeader.account ctx.input ctx.frame hi orig
  have valid := ((LaneEndCashRow.loaded (e:=e) (margin ctx).1 ctx.ms view ctx.program).mp yes).1
  simp only [LaneEndCashRow.valid,FirmWriteRule.record,Bool.and_eq_true,beq_iff_eq] at valid
  exact .inr ⟨l,by rw [last,MakerClock.bind op,yes],seen ctx.input lo hi orig (by change _ = 76;grind)⟩

theorem ledger (room : 96 ≤ t.stackSp.toNat) :
    Failed t (LaneEndLedgerView.run p xs n (ptr p xs 3) pid) ∨
      ∃ l u, LaneEndLedgerView.run p xs n (ptr p xs 3) pid t = .ok l u ∧ Frame t u 96 ∧
        Seen s p xs 82 ∧ Seen s p xs 76 := by
  rcases domain ctx with ⟨c,v,err,tr⟩|⟨dom,op,one⟩
  · exact .inl ⟨c,v,by rw [LaneEndLedgerView.sequence,LaneEndCounter.fail err],tr⟩
  rcases LaneEndProbe.derived room (ptr p xs 3) dom pid with ⟨c,v,err,tr⟩|⟨u,_,found,fr,key⟩
  · exact .inl ⟨c,v,by rw [LaneEndLedgerView.sequence,MakerClock.bind op,LaneEndCounter.fail err],tr⟩
  rcases cash (later ctx fr) key with ⟨c,v,err,tr⟩|⟨l,hit,two⟩
  · exact .inl ⟨c,v,by rw [LaneEndLedgerView.sequence,MakerClock.bind op,MakerClock.bind found,err],
      tr.trans fr.trace⟩
  exact .inr ⟨l,u,by rw [LaneEndLedgerView.sequence,MakerClock.bind op,MakerClock.bind found,hit],
    fr,one,two⟩

end Program.LaneEndSeenCash
