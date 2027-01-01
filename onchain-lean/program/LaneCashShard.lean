import LaneCashWitness

namespace Program.LaneCashShard
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput CollectTable CollectView
open AccountView (dataPtr keyPtr)
open Governance (Env)
variable {s t u : SvmState} {ctx q acc pid domain : Ptr} {xs : List Raw} {used : List Key}
  {k dom : Key} {x : Raw} {e : Env}
open CollectShardCheck (Valid Links)
open CollectShard (Derived)
variable {slot : Ptr} {market : UInt32}

theorem width (im : Image s acc x) (hi : x.data.length < 2^64)
    (run : CollectShard.inspect ctx slot acc s = .ok q t) : x.data.length = 88 := by
  rw [CollectShard.inspect,bind_ok_iff,OwnerContext.one] at run
  obtain ⟨u,first,rest⟩ := run
  obtain ⟨_,eq⟩ := (requireWritable_ok_iff ..).mp first
  subst u
  have read : loadU64 ctx 0 s = .ok (s.readU64 ctx) s := by
    simp only [loadU64,rawLoadU64,UInt64.add_zero]
  rw [CollectSequence.bind read,bind_ok_iff,OwnerContext.one] at rest
  obtain ⟨y,record,_⟩ := rest
  exact LaneCashSchema.size im hi record

theorem quiet (ctx slot acc : Ptr) : BankTrace.Silent (CollectShard.inspect ctx slot acc) := by
  unfold CollectShard.inspect
  exact BankTrace.bind (BankTrace.writable _ _) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (BankAdminCheck.header _ _ _ _ _) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (BankTrace.key _ _ _) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (BankTrace.require _ _) fun _ =>
    fun _ => rfl

theorem linked (v : View s ctx xs used) (links : Links s ctx slot e dom market)
    (fr : Effect s t ctx 104) (im : Image (input t) acc x) (p : Ptr) (u : SvmState) :
    CollectShard.inspect ctx slot acc t = .ok p u ↔
      Valid e x dom market ∧ p = dataPtr acc ∧ u = t := by
  have lo := v.lo
  have hi := v.hi
  have level := fr.level
  have len := im.bytes.fits
  have low : 0x400000000 ≤ (dataPtr acc).toNat := im.above
  by_cases size : x.data.length = 88
  · exact CollectShardCheck.linked v links fr im size p u
  · constructor
    · intro run
      exact False.elim (size (width (CollectTable.image im (by omega)) (by omega) run))
    · rintro ⟨⟨_,schema,_⟩,_⟩
      exact False.elim (size ((CollectShardCheck.header e x).mpr schema).2.2.1)

theorem decision (v : View s ctx xs used) (links : Links s ctx slot e dom market)
    (room : 104 ≤ s.stackSp.toNat) (addr : Derived s ctx slot k) :
    (∃ x acc t, RiskWire.lookup xs k = some x ∧ Valid e x dom market ∧
      Image (input t) acc x ∧ View t ctx xs (k::used) ∧ Effect s t ctx 104 ∧
      Collect.shard ctx slot s = .ok (dataPtr acc) t) ∨
    (¬(∃ x, RiskWire.lookup xs k = some x ∧ Valid e x dom market) ∧
      ∃ code t, Collect.shard ctx slot s = .err code t ∧ traceOf t = traceOf s) := by
  cases sel : RiskWire.lookup xs k with
  | none =>
    obtain ⟨t,fail,fr⟩ := CollectShard.missing v room addr sel
    exact Or.inr ⟨by simp,6027,t,fail,fr.trace⟩
  | some x =>
    obtain ⟨a,t,eq,im,next,fr⟩ := CollectShard.hit v room addr sel
    by_cases ok : Valid e x dom market
    · have step := (linked v links fr im (dataPtr a) t).mpr ⟨ok,rfl,rfl⟩
      exact Or.inl ⟨x,a,t,rfl,ok,im,next,fr,eq.trans step⟩
    · have silent := quiet ctx slot a t
      cases run : CollectShard.inspect ctx slot a t with
      | ok p u => exact False.elim (ok ((linked v links fr im p u).mp run).1)
      | err c u =>
        rw [run] at silent
        exact Or.inr ⟨by simpa using ok,c,u,eq.trans run,(show traceOf u = traceOf t from silent).trans fr.trace⟩

end Program.LaneCashShard
