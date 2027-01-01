import PlacementAliasPage

namespace Program.PlacementAliasWindow
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBankTail (count)
open PlacementSeekMask (Original AtKey)
open PlacementPackedCheck (step)
open PlacementPackedTrailer (rev answer)
open CollectSequence (bind)
open AccountImage (KeyAt)
variable {s t u v w z : SvmState} {p len height mask i q pid id clock : Ptr}
    {xs : List SerializedAccSpec} {e : Governance.Env} {k : Key} {used : Nat}

open PlacementChosen (cursor)
open PlacementBankWitness (index)
open PlacementTickPass (position)
open PlacementPositionRule (address)
open PlacementPositionRoute (start request page)
open PlacementPackedDecision (scratch)
open PlacementBranchStart (buffer)
open PlacementBankOrder (branch)
open PlacementContext (base state)
open BankTable (descriptor record)
open CollectTable (input)
variable {ip : Raw} {b : UInt8} {ctx : Ptr} {a y : SvmState} {m n : Nat}

open PlacementAliasSlot (Passive Selected)
open PlacementContext (Pointers)
open MakerClock (ptr stamp)
open PlacementBankClock (Read)
open PlacementRequestRoute (prepare check post)
variable {rt : StartRule.Runtime} {prior : Ptr}

open PlacementAliasPage (Window Enter)
open PlacementMemberKeep (Local)
variable {r dst acc : Ptr} {raw : Raw}

theorem localStep (win : Window s t p len xs ctx m) (f : Local t u ctx n) :
    Window s u p len xs ctx (m+n) := by
  have lo := win.lo
  have hi := win.hi
  have limit := s.stackSp.toNat_lt
  have outer := win.frame.level
  have inner := f.level
  have same (offset : Nat) (bound : offset ≤ 152) :
      u.readU64 (ctx+UInt64.ofNat offset) = t.readU64 (ctx+UInt64.ofNat offset) := by
    have eq : (ctx+UInt64.ofNat offset).toNat = ctx.toNat+offset :=
      u64_add_ofNat_toNat_noWrap (by omega)
    apply MemBytes.readU64_of_mem_eq (by omega)
    intro j ge lt
    exact f.keep j (by omega) (.inl (by omega))
  have mask : u.readU64 (ctx+32) = t.readU64 (ctx+32) := same 32 (by decide)
  refine ⟨⟨by omega,?_,f.trace.trans win.frame.trace⟩,by omega,hi,
    (same 24 (by decide)).trans win.countAt,(same 152 (by decide)).trans win.first,
    by rw [mask];exact win.marked⟩
  intro j ge
  exact (f.keep j (by omega) (.inr (by omega))).trans (win.frame.keep j ge)

theorem advance (win : Window s t p len xs ctx m) (f : Frame t u n) :
    Window s u p len xs ctx (m+n) :=
  localStep (n:=n) win ⟨f.level,f.trace,fun j ge _ => f.keep j ge⟩

theorem marked (win : Window s t p len xs ctx m)
    (orig : Original xs ((CollectLookup.mark t ctx i).readU64 (ctx+32))) :
    Window s (CollectLookup.mark t ctx i) p len xs ctx m := by
  have hi := win.hi
  have limit := s.stackSp.toNat_lt
  have a : (ctx+24).toNat = ctx.toNat+24 := u64_add_ofNat_toNat_noWrap (k:=24) (by omega)
  have b : (ctx+32).toNat = ctx.toNat+32 := u64_add_ofNat_toNat_noWrap (k:=32) (by omega)
  have c : (ctx+152).toNat = ctx.toNat+152 := u64_add_ofNat_toNat_noWrap (k:=152) (by omega)
  refine ⟨PlacementSeekWindow.kept win.frame (by omega),win.lo,hi,?_,?_,orig⟩
  · rw [CollectLookup.mark,MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega)]
    exact win.countAt
  · rw [CollectLookup.mark,MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega)]
    exact win.first

theorem pick (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (pass : Passive xs)
    (win : Window s t p len xs ctx m) (key : KeyAt t q k)
    (ok : TickSelect.findPage ctx q t = .ok acc u) :
    Window s u p len xs ctx m ∧ ∃ raw, Image (input u) acc raw := by
  have hi := win.hi
  have before : PlacementSeekSelect.Context s t p xs len ctx m :=
    ⟨h.bank,win.frame,ready.1.1,ready.2.1.2.2.2.1,win.countAt,win.first,by omega,win.marked⟩
  obtain ⟨⟨j,hit,rfl,rfl⟩,orig⟩ := PlacementSeekSelect.tick before key ok
  have later := marked win orig
  have data := BankWithdrawalSlot.image h.bank hit.1 hit.2.1 (pass _ (by omega) hit.1 hit.2.1)
  exact ⟨later,_,CollectTable.moved (BankWithdrawalSlot.stable h.bank later.frame) data⟩

end Program.PlacementAliasWindow
