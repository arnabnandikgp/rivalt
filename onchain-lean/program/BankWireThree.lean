import BankWireMany

namespace Program.BankWireThree
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankTriple BankWireSupport
variable {xs : List SerializedAccSpec} {r : Runtime} {keys : Nat → Key}
    {a b d : SerializedAccSpec} (wire : ValidSerializedInput s p xs len)
    (size : 8 ≤ len)
open BankWireMany

theorem selector {m q width : Ptr} (ok : OwnerPair.select m q width s = .ok () t) :
    BankExtra.two (s.readU64 q) := by
  unfold OwnerPair.select at ok
  split at ok
  · right
    simp only [Owner.check,bind_ok_iff,OwnerContext.one,require_ok_iff,beq_iff_eq,
      loadU64,rawLoadU64,UInt64.add_zero] at ok
    grind
  left
  simp only [Owner.check,bind_ok_iff,OwnerContext.one,require_ok_iff,beq_iff_eq,
    loadU64,rawLoadU64,UInt64.add_zero] at ok
  grind

theorem pair (h : BankCalls.Context s p a d len r) (size : 8 ≤ len)
    (tag : triple ((message s p [a,d] len).take 8)) : Refused s p := by
  rcases BankWireReentry.decode h.wire with err | ⟨w,path⟩
  · exact ⟨_,_,err,rfl,by rw [err];rfl⟩
  have no : ¬ GovernProof.Success (OwnerWire.entry p s) := by
    rintro ⟨t,ok⟩
    rw [path] at ok
    obtain ⟨inv,init⟩ := BankWirePrepared.required h ok
    obtain ⟨u,ready,step⟩ := BankWirePrepared.prepared inv init w
    rw [step] at ok
    split at ok
    · split at ok
      · have image := (BankPair.inputs inv).1
        have keep := OwnerScratch.keepInput image.ix image.aboveIx ready.above
        have bound : 8 ≤ (message s p [a,d] len).length := by
          rw [message,length]
          exact UInt64.le_iff_toNat_le.mp size
        rcases selector ok with retire|grant
        · rw [(AccountImage.tagEq keep bound _).mp retire] at tag
          exact (by unfold triple;decide : ¬ triple OwnerRetire.closeTag) tag
        rw [(AccountImage.tagEq keep bound _).mp grant] at tag
        exact (by unfold triple;decide : ¬ triple OwnerGrant.tag) tag
      contradiction
    contradiction
  obtain ⟨code,u,err,visible⟩ := BankShape.rollback (s := s) no
  have trace : observed (OwnerWire.entry p s) = traceOf s := by
    rw [path]
    exact BankWireHeader.pair _ _ _ _ _ s
  rw [err] at trace
  exact ⟨code,u,err,trace,visible⟩

theorem extra (o m ip pid ix len tag : Ptr) : BankExtra.Denied (OwnerWire.extraChild o m ip pid ix len tag) := by
  unfold OwnerWire.extraChild
  apply BankExtra.thenDenied (BankTrace.original _ _)
  intro
  apply BankExtra.thenDenied (BankTrace.signature _ _)
  intro
  apply BankExtra.thenDenied (BankChecks.margin _ _ _ _)
  intro
  apply BankExtra.thenDenied (BankChildTrace.position _ _ _)
  intro
  apply BankExtra.thenDenied (BankChildTrace.arguments _ _ _)
  exact fun _ state => ⟨_,state,rfl,rfl⟩

theorem different (p q code : Ptr) : BankTrace.Silent (requireKeyNe p q code) := by
  unfold requireKeyNe
  apply BankTrace.bind
  · intro s
    unfold pubkeyEq
    simp only [Bind.bind,SolanaM.bind,rawLoadU64]
    split
    · rfl
    simp only [SolanaM.bind,rawLoadU64]
    split
    · rfl
    simp only [SolanaM.bind,rawLoadU64]
    split <;> rfl
  exact fun _ => BankTrace.require _ _

theorem surplus (o m d pid len : Ptr) : BankExtra.Denied (OwnerWire.extraTransfer o m d pid len) := by
  simp only [OwnerWire.extraTransfer,Owner.transferCheck,GovernRole.assoc]
  apply BankExtra.thenDenied (BankTrace.original _ _)
  intro
  apply BankExtra.thenDenied (BankTrace.signature _ _)
  intro
  apply BankExtra.thenDenied (BankChecks.margin _ _ _ _)
  intro
  apply BankExtra.thenDenied (BankChecks.margin _ _ _ _)
  intro
  apply BankExtra.thenDenied (different _ _ _)
  intro
  apply BankExtra.thenDenied (BankTrace.key _ _ _)
  intro
  apply BankExtra.thenDenied (BankTrace.require _ _)
  exact fun _ state => ⟨_,state,rfl,rfl⟩

theorem market (m a pid : Ptr) : BankTrace.Silent (Owner.marketContext m a pid) := by
  have header : BankTrace.Silent (OwnerContext.header a pid) := by
    unfold OwnerContext.header Owner.marketRecord
    apply BankTrace.bind
    · apply BankTrace.bind (fun _ => rfl)
      intro
      apply BankTrace.bind (BankTrace.original _ _)
      exact fun _ => BankTrace.key _ _ _
    intro
    apply BankTrace.bind (fun _ => rfl)
    intro
    apply BankTrace.bind (BankTrace.require _ _)
    intro
    apply BankTrace.bind (fun _ => rfl)
    exact fun _ => BankTrace.require _ _
  have addr : BankTrace.Silent (OwnerContext.address a pid) := by
    intro state
    have quiet : BankTrace.Silent (OwnerScratch.checkKey (state.stackSp-88) 3 pid 56
        (AccountView.keyPtr a)) := by
      unfold OwnerScratch.checkKey
      apply BankTrace.bind (BankTrace.response _ _ _ _)
      intro
      apply BankTrace.bind (BankTrace.require _ _)
      exact fun _ => BankTrace.key _ _ _
    exact quiet (OwnerScratch.marketArgs state a)
  change BankTrace.Silent (OwnerIndex.context m a pid)
  rw [OwnerContext.components]
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind header
  intro
  apply BankTrace.bind addr
  intro
  unfold OwnerContext.eligible
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  exact fun _ => BankTrace.key _ _ _

theorem surplusMarket (o m a pid : Ptr) : BankExtra.Denied (OwnerWire.extraAttach o m a pid) := by
  unfold OwnerWire.extraAttach
  apply BankExtra.thenDenied (BankTrace.original _ _)
  intro
  apply BankExtra.thenDenied (BankTrace.signature _ _)
  intro
  apply BankExtra.thenDenied (BankChecks.margin _ _ _ _)
  intro
  apply BankExtra.thenDenied (market _ _ _)
  exact fun _ state => ⟨_,state,rfl,rfl⟩

theorem denied (env : BankOwner.Environment s p xs len r)
    (size : 8 ≤ len) (tag : triple ((message s p xs len).take 8)) (wrong : xs.length ≠ 3) :
    Refused s p := by
  by_cases small : xs.length < 2
  · unfold Refused
    rw [BankWirePair.other env.wire small]
    exact ⟨_,_,rfl,rfl,rfl⟩
  by_cases n : xs.length = 2
  · obtain ⟨a,d,rfl⟩ := BankOwner.two n
    exact pair (env.runtime a d rfl) size tag
  unfold Refused
  have large : UInt64.ofNat xs.length > 3 := by
    rw [gt_iff_lt,UInt64.lt_iff_toNat_lt,UInt64.toNat_ofNat',Nat.mod_eq_of_lt env.wire.lenLt64]
    change 3 < xs.length
    omega
  rw [route env.wire size tag (by omega),ite_eq_left large]
  split
  · obtain ⟨code,u,err,quiet⟩ := extra (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
      (OwnerPair.program p xs len) (afterAccsPtr p xs+8) len (s.readU64 (afterAccsPtr p xs+8)) s
    exact ⟨_,_,err,quiet,by rw [err];rfl⟩
  split
  · obtain ⟨code,u,err,quiet⟩ := surplus (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
      (OwnerPair.program p xs len) len s
    exact ⟨_,_,err,quiet,by rw [err];rfl⟩
  split
  · obtain ⟨code,u,err,quiet⟩ := surplusMarket (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
      (OwnerPair.program p xs len) s
    exact ⟨_,_,err,quiet,by rw [err];rfl⟩
  rw [BankCount.other env.wire n wrong]
  exact ⟨_,_,rfl,rfl,rfl⟩

end Program.BankWireThree
