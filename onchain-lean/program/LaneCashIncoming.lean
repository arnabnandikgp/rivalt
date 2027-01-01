import LaneCashReplica

namespace Program.LaneCashIncoming
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashPlan (topUp)
open LaneCashOutcome (position)
open LaneCashProvisional (root ms)
open LaneCashDeposit (credit valid positionAfter)
open LaneCashProvision (Original)
open LaneCashReplica (EqualFields)
open LaneCashBank (Bank)
open LaneCashWindow (Window)
open CollectPoolLocator (Layout)
open CollectSequence (refused)
variable {s t : SvmState} {ctx m ip r n keyPtr : Ptr} {a : Accounts} {rows : List Raw}
    {older : List Key} {D : Layout}

def run (ctx m ip n : Ptr) : SolanaM Unit := do
  Owner.move (m+83) (ip+45) n
  memcpy (ctx+160) (ip+81) 48

structure Moved (s t : SvmState) (ctx m ip : Ptr) (a : Accounts) (n : Ptr) : Prop where
  valid : LaneCashDeposit.valid a n
  margin : BytesAt t m (root a (topUp a (credit a n))).data
  position : BytesAt t ip (positionAfter a n).data
  copy : EqualFields t ctx ip
  level : t.stackSp = s.stackSp
  quiet : traceOf t = traceOf s
  keep : ∀ j : Ptr, (j.toNat < ctx.toNat+160 ∨ ctx.toNat+208 ≤ j.toNat) →
    (j.toNat < m.toNat ∨ m.toNat+1698 ≤ j.toNat) →
    (j.toNat < ip.toNat ∨ ip.toNat+157 ≤ j.toNat) → t.mem j = s.mem j

theorem action (h : Original D s ctx m ip r keyPtr a) (n : Ptr) :
    (∃ t, run ctx m ip n s = .ok () t ∧ Moved s t ctx m ip a n) ∨
    (¬valid a n ∧ run ctx m ip n s = .err 6009 s) := by
  rcases LaneCashTopUp.action h n with ⟨ok,t,op,level,images⟩|⟨bad,op⟩
  · obtain ⟨lo,hi,mid,key,last,_⟩ := h.bounds
    have top := r.toNat_lt
    have span := (LaneCashReplica.span (ctx:=ctx) (ip:=ip) (by omega) (by omega)).1
    have copy := OwnerBytes.copyStep t _ _ _ span
    have pos : (ctx+160).toNat = ctx.toNat+160 := u64_add_ofNat_toNat_noWrap (k:=160) (by omega)
    have fixed (j : Ptr) (away : j.toNat < ctx.toNat+160 ∨ ctx.toNat+208 ≤ j.toNat) :=
      OwnerBytes.outside t _ _ _ span j
        (by unfold inSpanNat;rw [show (48:Ptr).toNat = 48 by rfl];omega)
    refine Or.inl ⟨_,(bind_ok_iff ..).mpr ⟨(),t,op,copy⟩,ok,
      FundEvent.move images.left (fun j _ _ => fixed j (by omega)),
      FundEvent.move images.right (fun j _ _ => fixed j (by omega)),
      LaneCashReplica.equal span copy,level,images.quiet,?_⟩
    intro j away mOut pOut
    exact (fixed j away).trans (images.frame j
      (by rw [ms h.shape];unfold inSpanNat;omega)
      (by rw [LaneCashDeposit.size h.shape];unfold inSpanNat;omega))
  · exact Or.inr ⟨bad,refused op _⟩

theorem carry (h : Original D s ctx m ip r keyPtr a) (bank : Bank D s ctx rows older)
    (window : Window D rows) (change : Moved s t ctx m ip a n) :
    Bank D t ctx rows older := by
  obtain ⟨lo,hi,mid,key,last,endAt⟩ := h.bounds
  apply LaneCashCarry.carry window bank
  exact ⟨by rw [change.level];exact h.below,
    fun j _ => change.keep j (by omega) (by omega) (by omega),
    fun j _ _ => change.keep j (by omega) (by omega) (by omega)⟩

end Program.LaneCashIncoming
