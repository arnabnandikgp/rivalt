import LaneCashIncoming

namespace Program.LaneCashDepositLimit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts money)
open LaneCashProvisional (Shape)
open LaneCashHealth (funded)
open LaneCashDeposit (credit positionAfter)
open CollectSequence (bind refused)
open LaneCashIncoming (Moved)
open TickMemberFunds (allowed)
open LaneEndSigns (wordNat)
variable {s t : SvmState} {ctx m ip r n layout extra : Ptr} {a : Accounts}

theorem room (shape : Shape a) (h : Moved s t ctx m ip a n) :
    allowed (t.readU64 (ip+45)) (t.readU64 (ip+149)) ↔
      funded (credit a n).cash (money a).fraction := by
  have len := LaneCashDeposit.size shape n
  have write : read (positionAfter a n).data 45 8 = (credit a n).cash :=
    LaneEndField.store (by rw [shape.position];decide) (Nat.lt_of_le_of_lt h.valid.2.2.2 (by decide))
  have c : t.readU64 (ip+45) = word (positionAfter a n) 45 := OwnerRead.wordAt h.position 45 (by omega)
  have f : t.readU64 (ip+149) = word (positionAfter a n) 149 := OwnerRead.wordAt h.position 149 (by omega)
  rw [c,f]
  simp only [allowed,TickMemberFunds.funds,wordNat,write,
    LaneCashDeposit.unchanged shape n 149 8 (by decide),funded,Bool.and_eq_true,decide_eq_true_eq]
  rfl

def reservation (t : SvmState) (ip : Ptr) :=
  t.readU64 (ip+137) == 0 || t.readU32 (ip+145) != 0

theorem denied (t : SvmState) (ctx ip r layout cash : Ptr)
    (bad : ¬ allowed cash (t.readU64 (ip+149))) :
    Tick.after ctx r ip layout cash t = .err (if reservation t ip then 6009 else 6012) t := by
  rw [Tick.after,bind (show loadU64 ip 137 t = .ok (t.readU64 (ip+137)) t by rfl),
    bind (show loadU32 ip 145 t = .ok (t.readU32 (ip+145)) t by rfl)]
  change (SolanaM.require (reservation t ip) 6012 >>= _) t = _
  cases reservation t ip
  · exact refused (show SolanaM.require false 6012 t = .err 6012 t by rfl) _
  · rw [bind (show SolanaM.require true 6012 t = .ok () t by rfl),
      bind (show loadU64 layout 46 t = .ok (t.readU64 (layout+46)) t by rfl),
      refused (TickMemberRoute.invalid t (ctx+328) ip (ctx+160) cash (t.readU64 (layout+46)) bad)]
    rfl

theorem stop (shape : Shape a) (h : Moved s t ctx m ip a n)
    (bad : ¬funded (credit a n).cash (money a).fraction) (r layout extra : Ptr) :
    LaneCash.migrate ctx layout r ip extra t =
      .err (if reservation t ip then 6009 else 6012) t := by
  rw [LaneCash.migrate,bind (show loadU64 ip 45 t = .ok (t.readU64 (ip+45)) t by rfl),
    refused (denied _ _ _ _ _ _ (mt (room shape h).mp bad))]

end Program.LaneCashDepositLimit
