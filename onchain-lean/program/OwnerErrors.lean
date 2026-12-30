import OwnerAdmission
import Venue.OwnerFault

/-! Ordered errors for the canonical attachment instruction, once the
runtime and framework account constraints have been satisfied. -/
namespace Program.OwnerErrors
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Venue.Membership
open OwnerIndex OwnerEntry OwnerAdmission OwnerFault

def reason : SvmStep Unit → Option Fault
  | .ok _ _ => none
  | .err code _ => some (.custom code.toNat)

def tailRules (raw : Raw) (id : UInt32) : List Rule :=
  [(word raw (154 + 96*read raw.data 150 4) == 0,.custom 6042),
    ((slots raw).length < 16,.custom 6011),
    (!((slots raw).map Prod.fst).contains id.toNat,.custom 6007),revision raw]

theorem scanned {s start : SvmState} {m n a program : Ptr} {raw : Raw} {id : UInt32}
    (ready : OwnerScan.prepare m a program start = .ok (m+154,n,id.toUInt64) s)
    (im : Image s m n raw) (sorted : (slots raw).Pairwise before) :
    reason (Owner.attach m a program start) =
      first [(!((slots raw).map Prod.fst).contains id.toNat,.custom 6007),revision raw] := by
  by_cases dup : id.toNat ∈ (slots raw).map Prod.fst
  · have locate := dup
    simp only [slots,List.mem_map,List.mem_range] at locate
    obtain ⟨_,⟨i,hi,rfl⟩,same⟩ := locate
    have live := im.count.symm ▸ hi
    have target : s.readU32 (OwnerScan.loc (m+154) i) = id := by
      rw [im.id i live,← UInt32.toNat_inj]
      exact same
    obtain ⟨u,err⟩ := OwnerScan.rejectDuplicate _ _ _ _ _ _ _ _ ready
      (capacity im) im.room i live (by rw [target])
    rw [err]
    simp [reason,first,dup]
  obtain ⟨idx,gap,_⟩ := Placement.locate (Membership.fresh id) _ sorted dup
  have step := OwnerFresh.insertion _ _ _ _ _ _ _ _ ready
    (OwnerFresh.layout m n im.fits im.room) (fromHeaders im (id := id) gap)
  rw [im.sequence] at step
  cases bump : Transfer.next (word raw 101) with
  | none =>
    rw [bump] at step
    obtain ⟨u,err⟩ := step
    rw [err]
    simp [reason,first,dup,revision,bump]
  | some next =>
    rw [bump] at step
    obtain ⟨post,ok,_⟩ := step
    rw [ok]
    simp [reason,first,dup,revision,bump]

theorem afterChecks {s start : SvmState} {m a program : Ptr} {raw : Raw} {id : UInt32}
    (valid : context m a program start = .ok () s)
    (im : Readable s m a raw id) (sorted : (slots raw).Pairwise before)
    (bound : read raw.data 150 4 ≤ 16) :
    reason (Owner.attach m a program start) = first (tailRules raw id) := by
  let n := (s.readU32 (m+150)).toUInt64
  have count : n.toNat = Wire.read raw.data 150 4 := im.count
  have len : (slots raw).length = n.toNat := by simp [slots,count]
  have size : n ≤ 16 := UInt64.le_iff_toNat_le.mpr (by rw [count]; exact bound)
  have test := checked start s m a program valid
  change Owner.attach m a program start = (if n ≤ 16 then _ else _) at test
  rw [ite_eq_left size,im.session size] at test
  by_cases free : word raw (154 + 96 * Wire.read raw.data 150 4) = 0
  · rw [ite_eq_left free] at test
    by_cases room : n < 16
    · have ready : OwnerScan.prepare m a program start = .ok (m+154,n,id.toUInt64) s := by
        rw [prepareEq]
        simp only [Bind.bind,SolanaM.bind,valid,inputs]
        unfold n at *
        rw [ite_eq_left size,im.session size,ite_eq_left free,ite_eq_left room,im.target]
      have limit : n.toNat ≤ 15 := Nat.le_of_lt_succ (UInt64.lt_iff_toNat_lt.mp room)
      have image : Image s m n raw := ⟨im.fits,im.size,count,limit,free,im.sequence,
        fun i hi => im.headers i (by omega) (by omega)⟩
      have small : (slots raw).length < 16 := by omega
      rw [scanned ready image sorted]
      simp only [tailRules,first,free,beq_self_eq_true,small,decide_true,ite_true]
    · rw [ite_eq_right room] at test
      have full : ¬ (slots raw).length < 16 := fun h =>
        room (UInt64.lt_iff_toNat_lt.mpr (by rw [← len]; exact h))
      rw [test]
      simp [tailRules,first,reason,free,full]
  · rw [ite_eq_right free] at test
    rw [test]
    simp [tailRules,first,reason,free]

theorem inactive {s t : SvmState} {o m id : Ptr}
    (hdr : Authorized s o m id) (addr : marginAddress o m id s = .ok () t)
    (bound : t.readU32 (AccountView.dataPtr m+150) ≤ 16)
    (no : ¬ Live t (AccountView.dataPtr m)) :
    Owner.requireMargin o m id 6006 s = .err 6006 t := by
  have header := (headerCheck s s o m id).mpr ⟨hdr,rfl⟩
  have fail : ¬(t.readU8 (AccountView.dataPtr m+8) = 7 ∧
      t.readU8 (AccountView.dataPtr m+82) = 0) := fun h => no ⟨h.1,h.2,bound⟩
  rw [marginParts]
  simp only [Bind.bind,SolanaM.bind,header,addr,marginLive,loadU8,rawLoadU8,
    SolanaM.require,Bool.and_eq_true,beq_iff_eq,fail,ite_false,SolanaM.fail]

theorem unlisted {s t : SvmState} {m a id : Ptr}
    (hdr : OwnerContext.Header s a id) (addr : OwnerContext.address a id s = .ok () t)
    (no : ¬ OwnerContext.Eligible s t m (AccountView.dataPtr a)) :
    Owner.attach m a id s = .err 6006 (if s.readU8 (m+78) = 1 then t else s) := by
  rw [OwnerScan.attachEq,prepareEq,OwnerContext.components]
  by_cases cross : s.readU8 (m+78) = 1
  case neg =>
    simp only [Bind.bind,SolanaM.bind,loadU8,rawLoadU8,SolanaM.require,beq_iff_eq,cross,ite_false]
    rfl
  have header := (OwnerContext.headerCheck s s a id).mpr ⟨hdr,rfl⟩
  let x := AccountView.dataPtr a
  have keys := (pubkeyEq_ok_iff (x+10) (m+10)
    (decide (readPubkey t (x+10) = readPubkey t (m+10))) t t).mpr ⟨rfl,rfl⟩
  have failed : OwnerContext.eligible m x t = .err 6006 t := by
    simp only [OwnerContext.eligible,Bind.bind,SolanaM.bind,loadU8,rawLoadU8,
      SolanaM.require,Bool.and_eq_true,beq_iff_eq,requireKeyEq]
    by_cases ok : t.readU8 (x+8) = 7 ∧ t.readU8 (x+46) = 1
    · have bad : readPubkey t (x+10) ≠ readPubkey t (m+10) :=
        fun eq => no ⟨cross,ok.1,ok.2,eq⟩
      simp only [ok,true_and,ite_true,SolanaM.pure,keys,decide_eq_true_eq,bad,ite_false,SolanaM.fail]
    · simp only [ok,ite_false,SolanaM.fail]
  unfold x at failed
  rw [ite_eq_left cross]
  simp only [Bind.bind,SolanaM.bind,loadU8,rawLoadU8,SolanaM.require,beq_iff_eq,cross,
    ite_true,SolanaM.pure,header,addr,failed]

open scoped Classical in
theorem ordered (r : Runtime) (o m a : Raw) :
    first (OwnerFault.attach r o m a) =
      if Admitted r o m a then first (tailRules m (target a))
      else some (.custom 6006) := by
  unfold OwnerFault.attach
  rw [first]
  simp only [Admitted,target,Bool.and_eq_true,beq_iff_eq,and_assoc,tailRules]
  split <;> rename_i h <;> simp only [h,true_and,ite_true,ite_false]

structure Canonical (s t u : SvmState) (p : Ptr) (xs : List SerializedAccSpec) : Prop where
  signed : s.readU8 (signer p xs+ABI.accIsSignerOffset) ≠ 0
  header : Authorized s (signer p xs) (acc p xs) (pid s p xs)
  marginKey : marginAddress (signer p xs) (acc p xs) (pid s p xs) s = .ok () t
  bound : t.readU32 (parent p xs+150) ≤ 16
  marketHeader : OwnerContext.Header t (marketAcc p xs) (pid s p xs)
  marketKey : OwnerContext.address (marketAcc p xs) (pid s p xs) t = .ok () u

theorem run {s t u : SvmState} {p : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o m a : Raw} (link : Linked s p xs r o m a)
    (base : Canonical s t u p xs) :
    reason (Owner.entry p s) = first (OwnerFault.attach r o m a) := by
  have wire := OwnerImage.read64 link.ix 0 (by decide)
  have ix : s.readU64 (afterAccsPtr p xs + 8) = OwnerEntry.tag := by
    rw [← UInt64.toNat_inj]
    rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at wire
    exact wire.trans (by decide)
  rw [ordered]
  by_cases live : Live t (parent p xs)
  · have auth : Authority s p xs t :=
      ⟨link.first,base.signed,base.header,base.marginKey,live⟩
    have ma := (marginCheck s t (signer p xs) (acc p xs) (pid s p xs) 6006).mpr auth.2.2
    have step : Owner.entry p s = Owner.attach (parent p xs) (marketAcc p xs) (pid s p xs) t := by
      rw [entryStep link.serialized link.sizeIx link.count ix link.first base.signed]
      dsimp only
      rw [ma]
    rw [step]
    by_cases enabled : OwnerContext.Eligible t u (parent p xs) (AccountView.dataPtr (marketAcc p xs))
    · have all : Accounts s p xs t u := ⟨auth,base.marketHeader,base.marketKey,enabled⟩
      have good := (accounts link).mp ⟨t,u,all⟩
      rw [ite_eq_left good]
      have space := link.space
      have frame := OwnerScratch.marginFrame s t _ _ _ (by omega) base.marginKey
      have offset : t.stackSp.toNat + 104 = s.stackSp.toNat := by
        rw [frame.sp,u64_sub_toNat_noWrap (by change 104 ≤ _; omega),
          show (104:UInt64).toNat = 104 by rfl]; omega
      have second := OwnerScratch.marketFrame t u _ _ (by omega) base.marketKey
      have margin := OwnerScratch.keepInput link.margin link.aboveM frame
      have market := OwnerScratch.keepInput link.market link.aboveA frame
      have im := OwnerImage.readable _ _ _ _ _
        (OwnerScratch.keepInput margin (by have := link.aboveM; omega) second)
        (OwnerScratch.keepInput market (by have := link.aboveA; omega) second)
        link.size link.terms
      have ok := (OwnerContext.contextCheck t u (parent p xs) (marketAcc p xs) (pid s p xs)).mpr all.2
      exact afterChecks ok im link.sorted ((OwnerAdmission.live margin link.size).mp live).2.2
    · have bad : ¬ Admitted r o m a := by
        intro yes
        obtain ⟨t',u',valid⟩ := (accounts link).mpr yes
        have x := base.marginKey.symm.trans valid.1.2.2.2.1
        cases x
        have y := base.marketKey.symm.trans valid.2.2.1
        cases y
        exact enabled valid.2.2.2
      rw [ite_eq_right bad,unlisted base.marketHeader base.marketKey enabled]
      rfl
  · have bad : ¬ Admitted r o m a := by
      intro yes
      obtain ⟨t',auth⟩ := (authority link).mpr yes.1
      have x := base.marginKey.symm.trans auth.2.2.2.1
      cases x
      exact live auth.2.2.2.2
    rw [ite_eq_right bad,entryStep link.serialized link.sizeIx link.count ix link.first base.signed]
    dsimp only
    rw [inactive base.header base.marginKey base.bound live]
    rfl

abbrev ix : Bytes := [116,223,191,72,63,82,23,90]

theorem rollback {s t u scratch : SvmState} {p code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o m a : Raw} (link : Linked s p xs r o m a)
    (base : Canonical s t u p xs) (now : RiskWire.Clock)
    (failure : Owner.entry p s = .err code scratch) :
    first (checks r now ix [o,m,a]) = some (.custom code.toNat) ∧
    OwnerContract.receipt r now ix [o,m,a] = (false,[o,m,a],[]) := by
  have exactCode := run link base
  rw [failure] at exactCode
  have h : first (checks r now ix [o,m,a]) = some (.custom code.toNat) := by
    simpa only [checks,ix,reason,beq_self_eq_true,ite_true] using exactCode.symm
  exact ⟨h,OwnerFault.rollback _ _ _ _ _ h⟩

end Program.OwnerErrors
