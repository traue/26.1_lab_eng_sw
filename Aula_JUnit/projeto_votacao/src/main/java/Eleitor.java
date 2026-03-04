public class Eleitor {


    public String classificaEleitor(int idade) {

        if (idade < 0 || idade > 130) {
            return "Idade invalida";
        }

        if (idade <= 15) {
            return "Nao permitido";
        }

        if (idade >= 16 && idade < 18 || idade >= 70 && idade <= 129) {
            return "Facultativo";
        }

        return "Obrigatorio";
    }
}

